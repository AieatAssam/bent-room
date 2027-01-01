#if canImport(ARKit) && os(iOS)
import ARKit
import BentWorld
import CoreGraphics
import CoreVideo
import Foundation
import UIKit

/// Why the camera pose cannot be read. The player is shown the live camera instead of the room.
public enum ARSessionFailure: Sendable, Equatable {
    /// The player has not let the app use the camera. Only Settings can change that.
    case cameraAccessDenied
    /// This device cannot run world tracking.
    case unsupported
    /// Any other ARKit error, with its description.
    case failed(String)
}

/// Runs an ARKit world-tracking session and publishes the camera pose as a `PoseFrame`.
///
/// Tracking is gravity-aligned, so y is up. The origin is where the session started, and
/// the play area is measured from it. The origin is fixed for the whole of a game: only
/// `startNewWorld()` moves it, and setup and Mirror Hands call that before they begin. Nothing
/// else resets it, so a game never moves the origin under the player.
/// Horizontal planes are detected so that the floor's height can be estimated. Scene
/// reconstruction stays off, because nothing here needs it, so no LiDAR is needed.
@MainActor
public final class ARSessionDriver: NSObject, PoseSource, ARSessionDelegate {
    public var onFrame: ((PoseFrame) -> Void)?
    /// Called when the session cannot run, or stops on an error. An unavailable frame is
    /// published first, so the safety rules pause before this is called.
    public var onFailure: ((ARSessionFailure) -> Void)?
    /// The camera image of the latest frame, in the sensor's landscape orientation. Nil before the
    /// first frame, after a new world starts, and on the frames published when the session stops or is
    /// interrupted. An ARKit frame whose tracking is unavailable still carries its picture.
    /// Show it with `displayTransform(viewportSize:)`.
    public private(set) var cameraImage: CVPixelBuffer?
    /// The horizontal planes ARKit currently reports, kept up to date as they are added, changed
    /// and removed. Used to estimate the floor's height during setup.
    public private(set) var horizontalPlanes: [HorizontalPlane] = []

    public var isSupported: Bool { ARWorldTrackingConfiguration.isSupported }

    /// The smallest step, in seconds. An unavailable frame is this much later than the last
    /// frame, so it is never dropped as stale, and the clock still moves forward. This avoids
    /// relying on ARKit's clock matching the system uptime clock, which the headers do not say.
    private static let minimumStep = 1e-6

    private let session = ARSession()
    private var isRunning = false
    /// The last frame published. Its pose is kept for an unavailable frame, so the position
    /// stays where it was while tracking is lost.
    private var lastFrame: PoseFrame?
    /// The horizontal planes by anchor, so that an update replaces the plane it changes.
    private var planesByAnchor: [UUID: HorizontalPlane] = [:]

    public override init() {
        super.init()
        session.delegate = self
        // Delegate callbacks then arrive on the main queue, which is the main actor.
        session.delegateQueue = .main
    }

    public func start() {
        guard !isRunning else { return }
        run(options: [])
    }

    /// Starts a new world from where the phone is now, and forgets the planes and the picture of the old
    /// one. ARKit would otherwise wait to recognise the old world, which is wrong once the player has
    /// walked to another room. Only setup and Mirror Hands call it, never a game.
    public func startNewWorld() {
        planesByAnchor = [:]
        horizontalPlanes = []
        cameraImage = nil
        run(options: [.resetTracking, .removeExistingAnchors])
    }

    private func run(options: ARSession.RunOptions) {
        guard isSupported else {
            publishUnavailable()
            onFailure?(.unsupported)
            return
        }
        let configuration = ARWorldTrackingConfiguration()
        // Gravity alignment makes y up. Horizontal planes are found for the floor estimate.
        // Scene reconstruction is not switched on, so no LiDAR is needed.
        configuration.worldAlignment = .gravity
        configuration.planeDetection = [.horizontal]
        session.run(configuration, options: options)
        isRunning = true
    }

    public func stop() {
        guard isRunning else { return }
        isRunning = false
        // Pausing keeps the world origin, so a later start carries on in the same place.
        session.pause()
    }

    /// The projection that matches `cameraImage` for the portrait camera pose, in a view of
    /// `viewportSize` points. Depth runs from 0 (near) to 1 (far). Nil until ARKit has a frame.
    ///
    /// ARKit's matrix for an orientation goes with its view matrix for the same orientation, whose
    /// y axis already points up in portrait, as `CameraOrientation.portrait` does. No turn is needed.
    public func projection(viewportSize: CGSize, near: Float, far: Float) -> Mat4? {
        guard let camera = session.currentFrame?.camera else { return nil }
        let lens = camera.projectionMatrix(for: .portrait, viewportSize: viewportSize,
                                           zNear: CGFloat(near), zFar: CGFloat(far))
        return CameraOrientation.projection(lens: Mat4(arkit: lens), near: near, far: far)
    }

    /// The transform that shows `cameraImage` upright in portrait, in a view of `viewportSize`
    /// points. It maps normalised image coordinates to normalised view coordinates, so a
    /// shader that samples by view position needs its inverse. It uses ARKit's latest frame,
    /// which can be one newer than `cameraImage`. The viewport's aspect does not change between
    /// frames, so that is harmless.
    public func displayTransform(viewportSize: CGSize) -> CGAffineTransform? {
        session.currentFrame?.displayTransform(for: .portrait, viewportSize: viewportSize)
    }

    /// The camera's own numbers, for `-cameraReport`: the image, the lens, and how much of both a view of
    /// `viewportSize` points shows.
    public func report(viewportSize: CGSize) -> [String] {
        guard let frame = session.currentFrame, let format = session.configuration?.videoFormat else {
            return ["no camera frame yet"]
        }
        let camera = frame.camera
        let image = camera.imageResolution
        let focal = SIMD2(Double(camera.intrinsics.columns.0.x), Double(camera.intrinsics.columns.1.y))
        let shown = frame.displayTransform(for: .portrait, viewportSize: viewportSize)
        let share = CameraPicture.shownShare(a: shown.a, b: shown.b, c: shown.c, d: shown.d)
        var lines = ["captured \(CVPixelBufferGetWidth(frame.capturedImage))x\(CVPixelBufferGetHeight(frame.capturedImage))"
                         + " resolution \(image) tracking \(camera.trackingState)",
                     "format \(format.imageResolution) \(format.framesPerSecond) fps"
                         + " \(format.captureDeviceType.rawValue) position \(format.captureDevicePosition.rawValue)",
                     "focal \(focal) image sees \(CameraPicture.fieldOfView(length: image.width, focal: focal.x))"
                         + " by \(CameraPicture.fieldOfView(length: image.height, focal: focal.y)) degrees",
                     "display transform \(shown) shows \(share.width) of the image's width, \(share.height) of its height"]
        if let projection = projection(viewportSize: viewportSize, near: 0.01, far: 30) {
            let angle = CameraPicture.fieldOfView(projection: projection)
            lines.append("projection sees \(angle.across) across, \(angle.up) up, degrees")
        }
        let gravity = camera.transform.columns
        lines.append("sensor axes' height: x \(gravity.0.y) y \(gravity.1.y) z \(gravity.2.y)")
        return lines
    }

    nonisolated public func session(_ session: ARSession, didUpdate frame: ARFrame) {
        // Read what is needed here. The ARFrame itself is not kept, and it is not sent to the main actor.
        let pose = CameraOrientation.portrait(fromARKit: Mat4(arkit: frame.camera.transform))
        let time = frame.timestamp
        let tracking = trackingQuality(frame.camera.trackingState)
        let image = frame.capturedImage
        // Delegate callbacks run on the main queue (see init), which is the main actor.
        MainActor.assumeIsolated {
            self.publish(PoseFrame(time: time, cameraToDevice: pose, tracking: tracking), image: image)
        }
    }

    nonisolated public func session(_ session: ARSession, didFailWithError error: any Error) {
        let failure = arSessionFailure(error)
        MainActor.assumeIsolated {
            self.isRunning = false
            self.publishUnavailable()
            self.onFailure?(failure)
        }
    }

    nonisolated public func session(_ session: ARSession, didAdd anchors: [ARAnchor]) {
        let planes = horizontalPlaneUpdates(anchors)
        MainActor.assumeIsolated {
            self.applyPlanes(planes)
        }
    }

    nonisolated public func session(_ session: ARSession, didUpdate anchors: [ARAnchor]) {
        let planes = horizontalPlaneUpdates(anchors)
        MainActor.assumeIsolated {
            self.applyPlanes(planes)
        }
    }

    nonisolated public func session(_ session: ARSession, didRemove anchors: [ARAnchor]) {
        let removed = anchors.compactMap { ($0 as? ARPlaneAnchor)?.identifier }
        MainActor.assumeIsolated {
            for identifier in removed {
                self.planesByAnchor[identifier] = nil
            }
            self.horizontalPlanes = Array(self.planesByAnchor.values)
        }
    }

    nonisolated public func sessionWasInterrupted(_ session: ARSession) {
        MainActor.assumeIsolated {
            self.publishUnavailable()
        }
    }

    /// Lets ARKit try to find the old world again after an interruption, rather than starting a
    /// new one. Until it does, frames report limited tracking, which pauses play.
    nonisolated public func sessionShouldAttemptRelocalization(_ session: ARSession) -> Bool {
        true
    }

    /// Stores the planes from anchors that were added or changed, and republishes the list.
    private func applyPlanes(_ updates: [(UUID, HorizontalPlane)]) {
        guard !updates.isEmpty else { return }
        for (identifier, plane) in updates {
            planesByAnchor[identifier] = plane
        }
        horizontalPlanes = Array(planesByAnchor.values)
    }

    /// Publishes a frame that says tracking cannot be trusted, at the last pose.
    private func publishUnavailable() {
        let time = (lastFrame?.time ?? 0) + ARSessionDriver.minimumStep
        publish(PoseFrame(time: time, cameraToDevice: lastFrame?.cameraToDevice ?? .identity,
                          tracking: .lost(.unavailable)),
                image: nil)
    }

    /// Publishes a frame, unless it is not later than the last one. An ARKit frame captured
    /// before an interruption can arrive after the interruption, and must not move time back.
    private func publish(_ frame: PoseFrame, image: CVPixelBuffer?) {
        guard frame.time > (lastFrame?.time ?? -.infinity) else { return }
        lastFrame = frame
        cameraImage = image
        onFrame?(frame)
    }
}

/// A matrix as ARKit reports it.
private extension Mat4 {
    init(arkit m: simd_float4x4) {
        self.init(columns: m.columns.0, m.columns.1, m.columns.2, m.columns.3)
    }
}

/// The horizontal plane of each plane anchor in `anchors`, keyed by its identifier. The height is
/// the anchor's world y at the centre of the plane, and the area is its extent in square metres.
private func horizontalPlaneUpdates(_ anchors: [ARAnchor]) -> [(UUID, HorizontalPlane)] {
    anchors.compactMap { anchor -> (UUID, HorizontalPlane)? in
        guard let plane = anchor as? ARPlaneAnchor, plane.alignment == .horizontal else { return nil }
        let centre = plane.transform * SIMD4(plane.center.x, plane.center.y, plane.center.z, 1)
        let extent = plane.planeExtent
        let area = extent.width * extent.height
        return (plane.identifier, HorizontalPlane(height: centre.y, area: area))
    }
}

private func trackingQuality(_ state: ARCamera.TrackingState) -> TrackingQuality {
    switch state {
    case .normal: .normal
    case .limited(.insufficientFeatures): .lost(.tooPlain)
    case .limited(.excessiveMotion): .lost(.tooFast)
    case .limited(.initializing): .lost(.starting)
    case .limited(.relocalizing): .lost(.relocalising)
    case .limited: .lost(.limited)
    case .notAvailable: .lost(.unavailable)
    }
}

private func arSessionFailure(_ error: any Error) -> ARSessionFailure {
    if let arError = error as? ARError, arError.code == .cameraUnauthorized {
        return .cameraAccessDenied
    }
    return .failed(error.localizedDescription)
}
#endif

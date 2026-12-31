#if canImport(ARKit) && os(iOS)
import ARKit
import Foundation
import BentWorld
import CoreGraphics
import CoreVideo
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
/// the play area is measured from it. That origin must never move during a game, so no
/// reset option is ever passed, and a relocalisation is left to ARKit to find the old one.
/// Horizontal planes are detected so that the floor's height can be estimated. Scene
/// reconstruction stays off, because nothing here needs it, so no LiDAR is needed.
@MainActor
public final class ARSessionDriver: NSObject, PoseSource, ARSessionDelegate {
    public var onFrame: ((PoseFrame) -> Void)?
    /// Called when the session cannot run, or stops on an error. An unavailable frame is
    /// published first, so the safety rules pause before this is called.
    public var onFailure: ((ARSessionFailure) -> Void)?
    /// The camera image of the latest frame, in the sensor's landscape orientation. Nil
    /// while tracking is unavailable. Show it with `displayTransform(viewportSize:)`.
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
        session.run(configuration)
        isRunning = true
    }

    public func stop() {
        guard isRunning else { return }
        isRunning = false
        // Pausing keeps the world origin, so a later start carries on in the same place.
        session.pause()
    }

    /// The projection for the portrait camera pose: the same camera model as `CameraOrientation`,
    /// with depth from 0 (near) to 1 (far), as Metal expects. ARKit's matrix takes the sensor's
    /// own axes, so it is composed with the turn from the portrait camera to the sensor. Nil until
    /// ARKit has a frame.
    public func projection(viewportSize: CGSize, near: Float, far: Float) -> Mat4? {
        guard let frame = session.currentFrame else { return nil }
        let arkit = frame.camera.projectionMatrix(for: .portrait, viewportSize: viewportSize,
                                                  zNear: CGFloat(near), zFar: CGFloat(far))
        let sensor = Mat4(sensor: arkit)
        // OpenGL depth runs from -1 to 1. Metal wants 0 to 1, so clip z becomes (z + w) / 2 in each column.
        let metal = Mat4(columns: depthToMetal(sensor.columns[0]), depthToMetal(sensor.columns[1]),
                         depthToMetal(sensor.columns[2]), depthToMetal(sensor.columns[3]))
        return metal * CameraOrientation.portraitFromSensor
    }

    /// The transform that shows `cameraImage` upright in portrait, in a view of `viewportSize`
    /// points. It maps normalised image coordinates to normalised view coordinates, so a
    /// shader that samples by view position needs its inverse. It uses ARKit's latest frame,
    /// which can be one newer than `cameraImage`. The viewport's aspect does not change between
    /// frames, so that is harmless.
    public func displayTransform(viewportSize: CGSize) -> CGAffineTransform? {
        session.currentFrame?.displayTransform(for: .portrait, viewportSize: viewportSize)
    }

    nonisolated public func session(_ session: ARSession, didUpdate frame: ARFrame) {
        // Read what is needed here. The ARFrame itself is not kept, and it is not sent to the main actor.
        let pose = CameraOrientation.portrait(fromARKit: Mat4(sensor: frame.camera.transform))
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
                          tracking: .unavailable),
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

/// The pose as ARKit reports it, in the sensor's own axes.
private extension Mat4 {
    init(sensor m: simd_float4x4) {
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

/// One column of a projection matrix, with clip z mapped from -1...1 to 0...1.
private func depthToMetal(_ column: SIMD4<Float>) -> SIMD4<Float> {
    SIMD4(column.x, column.y, (column.z + column.w) / 2, column.w)
}

private func trackingQuality(_ state: ARCamera.TrackingState) -> TrackingQuality {
    switch state {
    case .normal: .normal
    case .limited: .limited
    case .notAvailable: .unavailable
    }
}

private func arSessionFailure(_ error: any Error) -> ARSessionFailure {
    if let arError = error as? ARError, arError.code == .cameraUnauthorized {
        return .cameraAccessDenied
    }
    return .failed(error.localizedDescription)
}
#endif

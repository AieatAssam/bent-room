#if canImport(CoreVideo) && canImport(CoreGraphics)
import BentAR
import BentRender
import BentWorld
import CoreGraphics
import Foundation
import os

/// The nearest and furthest virtual things drawn, in metres. Near is a centimetre, so a key held up to
/// the phone still draws; far covers the largest room the grid can make.
public enum CameraClip {
    public static let near: Float = 0.01
    public static let far: Float = 30
}

/// The log for camera failures. The screens show one line for each failure, so the detail is logged here.
private let cameraLog = Logger(subsystem: "BentRoom", category: "camera")

/// Logs a camera failure's detail, at the place the failure is made.
func logCameraFailure(_ message: String) {
    cameraLog.error("camera failed: \(message, privacy: .public)")
}

/// Why the camera cannot give poses. The screens show a line for each, never ARKit's own words.
public enum CameraProblem: Equatable, Sendable {
    /// The player has not let the app use the camera. Only Settings can change that.
    case denied
    /// This device cannot run world tracking.
    case unsupported
    /// Any other ARKit error, with its description.
    case failed(String)
}

/// What a screen needs from the camera: poses, the floor's planes, the picture behind the rooms and
/// the projection that matches it. `LiveFeed` is ARKit on a phone. `ScriptedFeed` is a walk for the
/// simulator, which has no camera.
@MainActor
public protocol CameraFeed: PoseSource {
    /// The horizontal planes found so far. Used to estimate the floor during setup.
    var horizontalPlanes: [HorizontalPlane] { get }
    /// Called once when the camera cannot run. Set before `start()`.
    var onProblem: ((CameraProblem) -> Void)? { get set }
    /// The projection for the rooms in a view of `viewportSize` points, or nil before the camera has a frame.
    func projection(viewportSize: CGSize, near: Float, far: Float) -> Mat4?
    /// The picture behind the rooms, or nil when there is no picture to show yet.
    func backdrop(viewportSize: CGSize) -> StageContent.Backdrop?
    /// Forgets the world the camera was in and starts a new one from where the phone is now. Only the app's
    /// reset calls it, when setup or Mirror Hands measures again, never during a game.
    func startNewWorld()
}

/// A camera feed that replays a walk, for the simulator and `-scriptedWalk`. It has no picture and no planes.
@MainActor
public final class ScriptedFeed: CameraFeed {
    /// The vertical field of view of the scripted camera, in radians: 60 degrees, a typical phone lens.
    public static let verticalFieldOfView = Float.pi / 3

    public var onProblem: ((CameraProblem) -> Void)?
    public let horizontalPlanes: [HorizontalPlane] = []
    private let source: ScriptedPoseSource

    public init(frames: [PoseFrame]) {
        source = ScriptedPoseSource(frames: frames)
    }

    public var onFrame: ((PoseFrame) -> Void)? {
        get { source.onFrame }
        set { source.onFrame = newValue }
    }

    public func start() {
        source.start()
    }

    public func stop() {
        source.stop()
    }

    /// Delivers every frame due by `time` at once, for tests that run a whole walk without waiting for it.
    public func advance(to time: Double) {
        source.advance(to: time)
    }

    public func projection(viewportSize: CGSize, near: Float, far: Float) -> Mat4? {
        guard viewportSize.width > 0, viewportSize.height > 0 else { return nil }
        return Mat4.perspective(verticalFieldOfView: ScriptedFeed.verticalFieldOfView,
                                aspect: Float(viewportSize.width / viewportSize.height), near: near, far: far)
    }

    public func backdrop(viewportSize: CGSize) -> StageContent.Backdrop? {
        .plain
    }

    /// Nothing to forget: the script is the same world every time.
    public func startNewWorld() {}
}

extension StageContent.FloorGrid {
    /// The grid seen from the camera at `cameraToPlay` (play-area coordinates), through `projection`.
    init(area: PlayArea, cameraToPlay: Mat4, projection: Mat4) {
        self.init(area: area, camera: Camera.seen(from: cameraToPlay, through: projection))
    }
}

extension StageContent.WalkedPath {
    /// The walked path seen from the camera at `cameraToPlan` (plan coordinates), through `projection`.
    init(points: [Vec2], cameraToPlan: Mat4, projection: Mat4) {
        self.init(points: points, camera: Camera.seen(from: cameraToPlan, through: projection))
    }
}

extension Camera {
    /// The camera at `cameraToWorld`, looking through `projection`. The eye is the camera's own position.
    static func seen(from cameraToWorld: Mat4, through projection: Mat4) -> Camera {
        let origin = cameraToWorld.columns[3]
        return Camera(eye: SIMD3(origin.x, origin.y, origin.z), view: cameraToWorld.inverse, projection: projection)
    }
}
#endif

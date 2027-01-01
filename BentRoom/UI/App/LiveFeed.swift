#if os(iOS)
import BentAR
import BentRender
import BentWorld
import CoreGraphics
import UIKit

/// The phone's camera: the one ARKit session, shown as the picture behind the rooms.
@MainActor
public final class LiveFeed: CameraFeed {
    private let driver = ARSessionDriver()

    public var onProblem: ((CameraProblem) -> Void)?

    public init() {
        driver.onFailure = { [weak self] failure in
            self?.onProblem?(LiveFeed.problem(failure))
        }
    }

    public var onFrame: ((PoseFrame) -> Void)? {
        get { driver.onFrame }
        set { driver.onFrame = newValue }
    }

    public var horizontalPlanes: [HorizontalPlane] { driver.horizontalPlanes }

    public func start() {
        driver.start()
    }

    public func stop() {
        driver.stop()
    }

    public func projection(viewportSize: CGSize, near: Float, far: Float) -> Mat4? {
        driver.projection(viewportSize: viewportSize, near: near, far: far)
    }

    public func backdrop(viewportSize: CGSize) -> StageContent.Backdrop? {
        guard let image = driver.cameraImage,
              let transform = driver.displayTransform(viewportSize: viewportSize) else { return nil }
        return .camera(image, displayTransform: transform)
    }

    /// The camera's numbers for `-cameraReport`.
    public func report(viewportSize: CGSize) -> [String] {
        driver.report(viewportSize: viewportSize)
    }

    public func startNewWorld() {
        driver.startNewWorld()
    }

    private static func problem(_ failure: ARSessionFailure) -> CameraProblem {
        switch failure {
        case .cameraAccessDenied:
            return .denied
        case .unsupported:
            return .unsupported
        case .failed(let message):
            logCameraFailure(message)
            return .failed(message)
        }
    }
}
#endif

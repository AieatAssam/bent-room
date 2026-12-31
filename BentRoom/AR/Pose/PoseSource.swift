/// Something that reports camera poses on the main actor: ARKit on a phone, or a script in tests.
public protocol PoseSource: AnyObject {
    /// Called once for each new pose, in time order.
    @MainActor var onFrame: ((PoseFrame) -> Void)? { get set }
    /// Begins delivering poses. Calling it while already running does nothing.
    @MainActor func start()
    /// Stops delivering poses. The source can be started again.
    @MainActor func stop()
}

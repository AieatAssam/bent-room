/// Replays a fixed list of camera poses. Tests step it with `advance(to:)`. `start()` runs the
/// same delivery in real time, so the app can be walked through without a phone.
///
/// Script time starts at the first frame's time. Each frame is delivered once, in order, when
/// script time reaches it. Delivery ends after the last frame.
///
/// `stop()` freezes script time and `start()` resumes it from that point. A restart therefore
/// carries on with the next undelivered frame: nothing is skipped or replayed. The time spent
/// stopped is not part of the script, so the walk is not made to catch up.
@MainActor
public final class ScriptedPoseSource: PoseSource {
    public var onFrame: ((PoseFrame) -> Void)?

    /// How often the real-time loop checks the clock. ARKit delivers about every 17 ms, so a
    /// 5 ms check adds little delay.
    static let tickInterval = Duration.milliseconds(5)

    private let frames: [PoseFrame]
    /// The next frame to deliver. Every frame before it has been delivered.
    private var next = 0
    /// Script time while stopped, or at the moment of the last stop.
    private var frozenTime: Double
    /// The real-time moment at which script time last resumed, or nil while stopped.
    private var resumedAt: ContinuousClock.Instant?
    private var ticker: Task<Void, Never>?

    /// Scripts are written by hand, so out-of-order frames are a bug in the script.
    public init(frames: [PoseFrame]) {
        precondition(zip(frames, frames.dropFirst()).allSatisfy { $0.time <= $1.time },
                     "Pose frames must be in time order")
        self.frames = frames
        frozenTime = frames.first?.time ?? 0
    }

    /// Script time now: the frozen time, plus the real time since the last start.
    private var scriptTime: Double {
        guard let resumedAt else { return frozenTime }
        return frozenTime + resumedAt.duration(to: ContinuousClock.now) / .seconds(1)
    }

    /// Delivers every frame due at or before `time`, in order. A frame is marked delivered
    /// before its callback runs, so a callback that calls `advance` again cannot repeat it.
    public func advance(to time: Double) {
        while next < frames.count, frames[next].time <= time {
            let frame = frames[next]
            next += 1
            onFrame?(frame)
        }
    }

    public func start() {
        guard resumedAt == nil else { return }
        resumedAt = ContinuousClock.now
        // The loop holds only a weak reference, so it does not keep the source alive.
        // Cancelling it on stop stops it at once, even while it is asleep.
        ticker = Task { [weak self] in
            while !Task.isCancelled, self?.tick() == true {
                try? await Task.sleep(for: ScriptedPoseSource.tickInterval)
            }
        }
    }

    public func stop() {
        guard resumedAt != nil else { return }
        frozenTime = scriptTime
        resumedAt = nil
        ticker?.cancel()
        ticker = nil
    }

    /// Delivers what is due, and reports whether the real-time loop should go on.
    private func tick() -> Bool {
        guard resumedAt != nil else { return false }
        advance(to: scriptTime)
        return next < frames.count
    }
}

import BentWorld

/// The one detector of tracking faults and position jumps. It keeps the last trusted sample, which
/// survives tracking loss, rooms baking and the next level, so a jump is always measured from where
/// the player was last trusted. A jump latches until the player confirms the space.
public struct PositionTrust: Sendable {
    /// How a sample was judged.
    public enum Verdict: Equatable, Sendable {
        /// Tracking is good and the sample is trusted.
        case trusted
        /// Tracking came back less than `trackingHold` seconds ago. The position is trusted, but the walk waits.
        /// It carries the reason that was lost, so that the words on the screen do not change for that second.
        case held(TrackingLoss)
        /// Tracking is not good. The position is not trusted.
        case lost(TrackingLoss)
        /// This sample is more than `SafetyMonitor.jumpLimit` from the last trusted one. Latched from now on.
        case jumped
        /// A jump is already latched. Nothing is trusted until `confirm()`.
        case latched
    }

    /// After tracking returns, the walk waits this long, in seconds of pose time, so that the player can
    /// read the notice and stop. The brief asks for a pause while tracking is limited, not for how long
    /// it lasts after it returns. One second is our choice.
    public static let trackingHold = 1.0

    /// The last sample that was trusted, or nil when there is none to compare with.
    public private(set) var last: PoseSample?
    /// True once a jump has latched, until `confirm()`.
    public private(set) var needsRecheck = false
    /// Why tracking was last lost, until the hold after it is over.
    private var loss: TrackingLoss?
    /// The time at which the hold ends, once tracking has returned.
    private var holdEnd: Double?

    public init() {}

    /// A detector that starts from a sample trusted earlier, such as the one at setup confirmation.
    public init(carrying sample: PoseSample) {
        last = sample
    }

    /// Judges one sample, in time order. A trusted sample becomes the new last trusted sample.
    public mutating func judge(_ sample: PoseSample) -> Verdict {
        guard !needsRecheck else { return .latched }
        if let lost = sample.tracking.loss {
            loss = lost
            holdEnd = nil
            return .lost(lost)
        }
        // The last trusted position is kept through a loss, so a return from loss is judged against it.
        if let last, sample.distance(to: last) > SafetyMonitor.jumpLimit {
            needsRecheck = true
            loss = nil
            holdEnd = nil
            return .jumped
        }
        last = sample
        guard let lost = loss else { return .trusted }
        let end = holdEnd ?? sample.time + PositionTrust.trackingHold
        guard sample.time < end else {
            loss = nil
            holdEnd = nil
            return .trusted
        }
        holdEnd = end
        return .held(lost)
    }

    /// The player has confirmed that the grid is still on clear ground. The next good sample starts afresh.
    public mutating func confirm() {
        needsRecheck = false
        last = nil
        loss = nil
        holdEnd = nil
    }
}

import BentAR
import BentWorld

/// Feeds a `SafetyMonitor` with synthetic camera samples at 60 per second, the rate
/// ARKit delivers them, and returns what the monitor said for each one.
struct WalkDriver {
    static let frameRate = 60.0
    /// The camera's height above the floor for every sample. It never changes, so it never counts as a jump.
    static let height = 1.4

    private(set) var monitor: SafetyMonitor
    private var frame = 0
    /// The direction the phone faces: the direction of travel of the walk that is being fed.
    private(set) var heading = Vec2(1, 0)

    init(monitor: SafetyMonitor) {
        self.monitor = monitor
    }

    /// Points along straight lines through `waypoints`, one per frame at `speed` metres per second.
    /// The first point is `waypoints[0]`, and each segment is split into equal steps.
    static func positions(through waypoints: [Vec2], speed: Double) -> [Vec2] {
        let step = speed / frameRate
        var points = [waypoints[0]]
        for (from, to) in zip(waypoints, waypoints.dropFirst()) {
            let count = max(1, Int(((to - from).length / step).rounded()))
            for i in 1...count {
                points.append(from + (to - from) * (Double(i) / Double(count)))
            }
        }
        return points
    }

    /// Walks through `waypoints` at `speed`, facing the direction of travel, and returns the output for every sample.
    mutating func walk(through waypoints: [Vec2], speed: Double, peeking: Bool = false) -> [SafetyOutput] {
        guard waypoints.count > 1 else {
            return [send(waypoints[0], peeking: peeking)]
        }
        var outputs: [SafetyOutput] = []
        for (index, (from, to)) in zip(waypoints, waypoints.dropFirst()).enumerated() {
            heading = (to - from) * (1 / (to - from).length)
            // Each leg starts on the point the last one ended on, so that point is sent once, with the first leg.
            let points = WalkDriver.positions(through: [from, to], speed: speed)
            for position in index == 0 ? points : Array(points.dropFirst()) {
                outputs.append(send(position, peeking: peeking))
            }
        }
        return outputs
    }

    /// The player has confirmed the grid after a jump, so the monitor carries on.
    mutating func confirmSpace() {
        monitor.confirmSpace()
    }

    /// Turns the phone to face `direction` for the samples that follow.
    mutating func face(_ direction: Vec2) {
        heading = direction
    }

    /// Sends one sample at `position`, with the next time step, facing the current heading.
    mutating func send(_ position: Vec2, tracking: TrackingQuality = .normal, peeking: Bool = false) -> SafetyOutput {
        let sample = PoseSample(position: position, height: WalkDriver.height,
                                time: Double(frame) / WalkDriver.frameRate, tracking: tracking)
        frame += 1
        return monitor.update(sample, heading: heading, peeking: peeking)
    }
}

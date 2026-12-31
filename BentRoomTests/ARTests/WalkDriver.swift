import BentAR
import BentWorld

/// Feeds a `SafetyMonitor` with synthetic camera samples at 60 per second, the rate
/// ARKit delivers them, and returns what the monitor said for each one.
struct WalkDriver {
    static let frameRate = 60.0

    private(set) var monitor: SafetyMonitor
    private var frame = 0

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

    /// Walks through `waypoints` at `speed` and returns the output for every sample.
    mutating func walk(through waypoints: [Vec2], speed: Double, peeking: Bool = false) -> [SafetyOutput] {
        var outputs: [SafetyOutput] = []
        for position in WalkDriver.positions(through: waypoints, speed: speed) {
            outputs.append(send(position, peeking: peeking))
        }
        return outputs
    }

    /// Sends one sample at `position`, with the next time step.
    mutating func send(_ position: Vec2, tracking: TrackingQuality = .normal, peeking: Bool = false) -> SafetyOutput {
        let sample = PoseSample(position: position, time: Double(frame) / WalkDriver.frameRate, tracking: tracking)
        frame += 1
        return monitor.update(sample, peeking: peeking)
    }
}

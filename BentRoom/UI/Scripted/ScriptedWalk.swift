import BentAR
import BentLevels
import BentWorld
import Foundation

/// A careful player finishing a level, as camera poses at 60 a second, for running the game without
/// a phone: `-scriptedWalk loop|flip|bent`.
///
/// The script turns the phone instantly at each corner. On video that looks like a cut, so the walk
/// turns it on the spot, at a steady pace, the short way round.
public struct ScriptedWalk: Sendable {
    /// Camera samples per second, as ARKit delivers them.
    public static let frameRate = 60.0
    /// The height of the camera above the floor, in metres: a phone held at chest height.
    public static let eyeHeight = 1.45
    /// How far the phone is tipped down, in radians: 20 degrees, so the floor is in the picture. At 8
    /// degrees the floor signs and everything the player put down stayed out of the picture.
    static let tiltDown = 20 * Double.pi / 180
    /// How fast the phone turns on the spot, on average, in radians per second: about 180 degrees a second.
    /// The easing speeds the turn up and slows it down, so its peak is 1.5 times this.
    static let turnRate = Double.pi
    /// Stillness before the walk, in seconds, so the first samples settle before anything moves.
    static let holdAtStart = 1.5
    /// Stillness after the last move, in seconds. Longer than `Tools/record-runs.sh` records, because the
    /// rooms are hidden as soon as the poses stop.
    static let holdAtEnd = 40.0

    public let level: LevelKind
    public let space: PlaySpace
    /// One pose for each sample, at 60 a second from time 0.
    public let poses: [PoseFrame]
    /// The taps for each pose, in the same order.
    private let taps: [[PlayerAction]]

    public init(level: LevelKind) {
        self.level = level
        let area = ScriptedWalk.area(for: level)
        space = PlaySpace.scripted(area: area)
        let steps = ScriptedPlayer.script(for: level, area: area)
        let timeline = ScriptedWalk.timeline(from: steps)
        poses = timeline.enumerated().map { index, sample in
            ScriptedWalk.pose(for: sample, time: Double(index) / ScriptedWalk.frameRate)
        }
        taps = timeline.map(\.actions)
    }

    /// The taps made on the pose at `index`.
    public func actions(at index: Int) -> [PlayerAction] {
        taps.indices.contains(index) ? taps[index] : []
    }

    /// The level named by `-scriptedWalk loop|flip|bent` in the launch arguments, if there is one.
    public static func level(arguments: [String]) -> LevelKind? {
        guard let flag = arguments.firstIndex(of: "-scriptedWalk"), arguments.indices.contains(flag + 1) else {
            return nil
        }
        switch arguments[flag + 1] {
        case "loop": return .loop
        case "flip": return .flip
        case "bent": return .bent
        default: return nil
        }
    }

    /// Loop and flip use 1.2 m cells on a 2 by 2 grid. Bent uses 1.0 m cells on a 3 by 3 grid.
    static func area(for level: LevelKind) -> PlayArea {
        switch level {
        case .loop, .flip:
            PlayArea(grid: PlayGrid(columns: 2, rows: 2), cellSize: 1.2)
        case .bent:
            PlayArea(grid: PlayGrid(columns: 3, rows: 3), cellSize: 1.0)
        }
    }

    /// A timeline sample: where the camera is, the heading in radians, and the taps.
    struct Sample {
        var position: Vec2
        var heading: Double
        var actions: [PlayerAction]
    }

    /// The script with the holds, and a turning sample at 60 a second for each change of heading.
    /// Each tap stays on the sample it was made on.
    static func timeline(from steps: [ScriptedStep]) -> [Sample] {
        guard let first = steps.first else { return [] }
        var samples: [Sample] = []
        let start = Sample(position: first.position, heading: heading(first.heading), actions: [])
        samples += Array(repeating: start, count: Int((holdAtStart * frameRate).rounded()))
        var previous: ScriptedStep?
        for scripted in steps {
            let angle = heading(scripted.heading)
            if let previous {
                let from = heading(previous.heading)
                let turn = shortestTurn(from: from, to: angle)
                let count = Int((abs(turn) / turnRate * frameRate).rounded(.up))
                for k in 1...max(count, 1) where abs(turn) > 0 {
                    let eased = smoothstep(Double(k) / Double(max(count, 1)))
                    samples.append(Sample(position: previous.position, heading: from + turn * eased, actions: []))
                }
            }
            samples.append(Sample(position: scripted.position, heading: angle, actions: scripted.actions))
            previous = scripted
        }
        if let last = steps.last {
            let end = Sample(position: last.position, heading: heading(last.heading), actions: [])
            samples += Array(repeating: end, count: Int((holdAtEnd * frameRate).rounded()))
        }
        return samples
    }

    /// The camera pose: at the position, facing the heading, tipped down a little, at eye height.
    static func pose(for sample: Sample, time: Double) -> PoseFrame {
        let eye = SIMD3<Float>(Float(sample.position.x), Float(eyeHeight), Float(-sample.position.y))
        // A camera looks down −z, so a quarter turn clockwise brings it to plan east, as bentframes does.
        let turn = Mat4.rotationY(Float(sample.heading - Double.pi / 2))
        let tilt = Mat4.rotationX(Float(-tiltDown))
        return PoseFrame(time: time, cameraToDevice: .translation(eye) * turn * tilt, tracking: .normal)
    }

    /// The short way round from one heading to another, in radians, between −π and π.
    static func shortestTurn(from: Double, to: Double) -> Double {
        atan2(sin(to - from), cos(to - from))
    }

    /// Eased from 0 to 1, with no speed change at either end.
    static func smoothstep(_ t: Double) -> Double {
        t * t * (3 - 2 * t)
    }

    static func heading(_ direction: Vec2) -> Double {
        atan2(direction.y, direction.x)
    }
}

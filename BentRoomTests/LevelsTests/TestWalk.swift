import BentAR
import BentLevels
import BentRender
import BentWorld
import XCTest

/// The 2x2 grid of 1.2 m cells, for the loop and flip levels.
let twoByTwo = PlayArea(grid: PlayGrid(columns: 2, rows: 2), cellSize: 1.2)
/// The 3x3 grid of 1.0 m cells, for the bent level.
let bentArea = PlayArea(grid: PlayGrid(columns: 3, rows: 3), cellSize: 1.0)

/// Walks a `GameSession` through waypoints at 60 samples a second, and records every frame.
struct TestWalk {
    static let frameRate = 60.0
    static let speed = 0.8
    /// The camera's height above the floor, the same for every sample.
    static let height = 1.4

    var session: GameSession
    private(set) var frames: [GameFrame] = []
    private(set) var position: Vec2
    var heading = Vec2(1, 0)
    private var sample = 0

    init(level: LevelKind, area: PlayArea, mode: GameSession.Mode = .story, start: Vec2, guided: Bool = false) {
        session = GameSession(level: level, area: area, mode: mode, guided: guided)
        position = start
        send()
    }

    /// Sends one sample at the current position, with the next time step.
    @discardableResult
    mutating func send(tracking: TrackingQuality = .normal, actions: [PlayerAction] = [],
                       peeking: Bool = false) -> GameFrame {
        let time = Double(sample) / TestWalk.frameRate
        sample += 1
        let frame = session.update(sample: PoseSample(position: position, height: TestWalk.height, time: time,
                                                      tracking: tracking),
                                   heading: heading, peeking: peeking, actions: actions)
        frames.append(frame)
        return frame
    }

    /// Walks in straight lines through `points` at walking pace, facing the direction of travel.
    mutating func walk(through points: [Vec2]) {
        let stepLength = TestWalk.speed / TestWalk.frameRate
        for target in points {
            let delta = target - position
            let length = delta.length
            guard length > 0 else { continue }
            heading = delta * (1 / length)
            let count = Int((length / stepLength).rounded(.up))
            let start = position
            for i in 1...count {
                // Half a step short of each waypoint, so that no sample lands exactly on a doorway's boundary.
                position = start + delta * ((Double(i) - 0.5) / Double(count))
                send()
            }
        }
    }

    /// Stands still for half a second, then makes one tap, optionally turning to face `facing` first.
    @discardableResult
    mutating func act(_ action: PlayerAction, facing: Vec2? = nil) -> GameFrame {
        if let facing {
            heading = facing
        }
        for _ in 0..<30 {
            send()
        }
        return send(actions: [action])
    }
}

/// Points for a walk from one place to another, close enough together that no two samples look like a jump.
enum WalkPath {
    /// The points after `start`, up to and including `end`, about 2 cm apart.
    static func steps(from start: Vec2, to end: Vec2) -> [Vec2] {
        let count = max(1, Int(((end - start).length / 0.02).rounded(.up)))
        return (1...count).map { start + (end - start) * (Double($0) / Double(count)) }
    }
}

/// The values with each run of repeats reduced to one.
func changes<T: Equatable>(_ values: [T]) -> [T] {
    var result: [T] = []
    for value in values where value != result.last {
        result.append(value)
    }
    return result
}

/// Every sound cue in the frames, in order.
func sounds(in frames: [GameFrame]) -> [SoundCue] {
    frames.flatMap(\.sounds)
}

/// How many times `cue` starts across the frames.
func count(_ cue: SoundCue, in frames: [GameFrame]) -> Int {
    sounds(in: frames).filter { $0 == cue }.count
}

/// The crossing counts of the door cues, in order.
func doorCounts(in frames: [GameFrame]) -> [Int] {
    sounds(in: frames).compactMap { sound -> Int? in
        if case let .door(crossings) = sound { return crossings }
        return nil
    }
}

/// How many thread pieces the frame draws.
func threadCount(_ frame: GameFrame) -> Int {
    frame.props.filter { $0.mesh == PropKeys.thread }.count
}

/// The mesh of a prop, if the frame has one with this key.
func prop(_ key: MeshKey, in frame: GameFrame) -> Prop? {
    frame.props.first { $0.mesh == key }
}

func isCirclePillar(_ objective: Objective) -> Bool {
    if case .circlePillar = objective { return true }
    return false
}

/// How many times `message` comes up across the frames, each showing counted once.
func showings(of message: GameMessage, in frames: [GameFrame]) -> Int {
    changes(frames.map(\.message)).filter { $0 == message }.count
}

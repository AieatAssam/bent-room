import BentAR
import BentWorld

/// One sample of a scripted walk: where the camera is, where the phone faces, and what the player does.
public struct ScriptedStep: Sendable {
    /// Seconds from the start of the walk.
    public var time: Double
    /// The camera position in play-area coordinates.
    public var position: Vec2
    /// The direction the phone faces, in play-area coordinates.
    public var heading: Vec2
    /// The taps made on this sample.
    public var actions: [PlayerAction]

    public init(time: Double, position: Vec2, heading: Vec2, actions: [PlayerAction]) {
        self.time = time
        self.position = position
        self.heading = heading
        self.actions = actions
    }
}

/// A careful player who finishes each level, as a list of samples.
public enum ScriptedPlayer {
    /// ARKit's camera rate, so each step is one camera frame.
    public static let frameRate = 60.0
    /// The height of the camera above the floor, in metres: a phone held at chest height.
    public static let eyeHeight = 1.45
    /// The camera's height above the floor, in metres, held for the whole walk. Only the jump check reads it.
    static let cameraHeight = 1.4
    /// Walking pace in metres per second. Well under the 1.2 m/s limit, so the walk is never told to slow down.
    static let walkSpeed = 0.8
    /// Seconds standing still before each action, so the player visibly decides to act.
    static let actionPause = 0.5
    /// The doors round the pillar at the south-west corner of the centre cell of the 3x3 grid, the pillar
    /// the level rings when the walk begins there. Anticlockwise, and the fifth door is the first again.
    static let circuit: [Edge] = [.west, .south, .east, .north, .west]

    /// Loop and flip use 1.2 m cells on a 2 by 2 grid. Bent uses 1.0 m cells on a 3 by 3 grid.
    public static func area(for level: LevelKind) -> PlayArea {
        switch level {
        case .loop, .flip:
            PlayArea(grid: PlayGrid(columns: 2, rows: 2), cellSize: 1.2)
        case .bent:
            PlayArea(grid: PlayGrid(columns: 3, rows: 3), cellSize: 1.0)
        }
    }

    /// A full walk that completes the level, from the start cell. Walks go through doorway centres and
    /// cell centres, in straight lines, so they never touch a wall, pillar or railing.
    public static func script(for level: LevelKind, area: PlayArea) -> [ScriptedStep] {
        let start = level == .bent ? GridCell(x: 1, y: 1) : GridCell(x: 0, y: 0)
        var walker = ScriptWalker(level: level, area: area, start: start)
        switch level {
        case .loop:
            walker.act(.primary)
            walker.walkRoute([.east])
        case .flip:
            let key = GameSession.keyPlan * area.cellSize
            let lock = GameSession.lockPlan * area.cellSize
            walker.walk(through: [walker.playPoint(key)])
            walker.act(.primary, facing: walker.playPoint(key))
            walker.walk(through: [walker.playPoint(lock)])
            walker.act(.primary, facing: walker.playPoint(lock))
            walker.walkRoute([.east])
            walker.walk(through: [walker.playPoint(lock)])
            walker.act(.primary, facing: walker.playPoint(lock))
        case .bent:
            walker.walkRoute(circuit)
            walker.act(.toggleHint)
            let beacon = walker.session.beaconRoom!
            walker.walkRoute(to: { $0.room == beacon })
            let home = walker.session.homeRoom
            walker.walkRoute(to: { $0.room == home })
        }
        return walker.steps
    }
}

/// Lays down a walk one sample at a time, feeding a session as it goes, so that later legs can be
/// planned from the state the session reports.
private struct ScriptWalker {
    let area: PlayArea
    var session: GameSession
    var steps: [ScriptedStep] = []
    var position: Vec2
    var heading = Vec2(1, 0)

    init(level: LevelKind, area: PlayArea, start: GridCell) {
        self.area = area
        session = GameSession(level: level, area: area, mode: .story)
        position = area.centre(of: start)
        // The first sample starts the session.
        record(actions: [])
    }

    private var sessionState: PlayerState { session.state! }

    /// A point in room coordinates, in play-area coordinates, for the room the player is in.
    func playPoint(_ roomPoint: Vec2) -> Vec2 {
        let state = sessionState
        return area.centre(of: state.cell) + state.pose.apply(roomPoint)
    }

    /// Adds one sample at the current position, and feeds it to the session.
    private mutating func record(actions: [PlayerAction]) {
        let time = Double(steps.count) / ScriptedPlayer.frameRate
        steps.append(ScriptedStep(time: time, position: position, heading: heading, actions: actions))
        let sample = PoseSample(position: position, height: ScriptedPlayer.cameraHeight, time: time,
                                tracking: .normal)
        _ = session.update(sample: sample, heading: heading, peeking: false, actions: actions)
    }

    /// Walks in straight lines through `points`, at walking pace, turning the phone to the direction of travel.
    mutating func walk(through points: [Vec2]) {
        let stepLength = ScriptedPlayer.walkSpeed / ScriptedPlayer.frameRate
        for target in points {
            let delta = target - position
            let length = delta.length
            guard length > 0 else { continue }
            let count = Int((length / stepLength).rounded(.up))
            let start = position
            heading = delta * (1 / length)
            for i in 1...count {
                // Half a step short of each waypoint, so that no sample lands exactly on a doorway's boundary.
                position = start + delta * ((Double(i) - 0.5) / Double(count))
                record(actions: [])
            }
        }
    }

    /// Walks through the physical doorways `edges`, one after another, through each cell's centre.
    mutating func walkRoute(_ edges: [Edge]) {
        var cell = sessionState.cell
        var points: [Vec2] = []
        for edge in edges {
            points.append(area.centre(of: cell) + area.layout.doorwayCentre(edge))
            cell = cell.stepped(edge)
            points.append(area.centre(of: cell))
        }
        walk(through: points)
    }

    /// Walks the fewest doors to the first state that satisfies `goal`.
    mutating func walkRoute(to goal: (PlayerState) -> Bool) {
        // The 3x3 grid joins every room of the bent level, so a route always exists.
        let route = RoutePlanner.route(from: sessionState, in: session.graph, grid: area.grid, to: goal)!
        walkRoute(route)
    }

    /// Stands still for the pause, then makes one tap. Turns the phone to `facing`, a point in play-area
    /// coordinates, first, so that the object is in view when the tap is made.
    mutating func act(_ action: PlayerAction, facing target: Vec2? = nil) {
        if let target {
            let towards = target - position
            heading = towards * (1 / towards.length)
        }
        for _ in 0..<Int((ScriptedPlayer.actionPause * ScriptedPlayer.frameRate).rounded()) {
            record(actions: [])
        }
        record(actions: [action])
    }
}

/// Feeds a script to a fresh story session, and returns what it reported for every sample.
public enum ScriptRunner {
    public static func run(_ script: [ScriptedStep], level: LevelKind, area: PlayArea) -> [GameFrame] {
        var session = GameSession(level: level, area: area, mode: .story)
        return script.map { step in
            session.update(sample: PoseSample(position: step.position, height: ScriptedPlayer.cameraHeight,
                                              time: step.time, tracking: .normal),
                           heading: step.heading, peeking: false, actions: step.actions)
        }
    }
}

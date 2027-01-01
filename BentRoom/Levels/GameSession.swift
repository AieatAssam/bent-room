import Foundation
import BentAR
import BentRender
import BentWorld

/// Plays one level, or free wandering, from a stream of camera samples.
///
/// The safety monitor decides where the player is and whether the walk may go on. The session
/// turns that into objectives, messages, props and sounds. It has no timers, lives or scores.
public struct GameSession: Sendable {
    /// Story plays a level. Wander is free walking, with only the player's figure in the rooms.
    public enum Mode: Sendable { case story, wander }

    /// How long a message stays on screen, in seconds: long enough to read one short line.
    public static let messageDuration = 3.0
    /// How close the hand must be to the lantern to find it again: about an arm's length.
    static let reach = 0.40
    /// How close the phone must be to the key or lock to act on it, in metres. It is longer than `reach`,
    /// so the player can act from a step back, while still facing the object.
    static let objectReach = 0.70
    /// Half the width of the view in which the key or lock can be acted on, in radians: 25 degrees either side
    /// of the way the phone faces. Outside it the object is not in view, so no button is offered.
    static let viewHalfAngle = 25 * Double.pi / 180
    /// The number of doorways from home to the beacon in level 3 part B.
    static let beaconDoorways = 3
    /// One footstep per this many metres walked: a typical stride, so the sound keeps pace with walking.
    static let footstepLength = 0.65
    /// Within this distance of a grid corner, the pillar there sounds its note. Close enough that the
    /// note means the player has come up to the pillar, not that it is across the room.
    static let pillarRadius = 0.45
    /// The bent level's rooms are the same in every session, so they are built once.
    static let bentGraph = HyperbolicGraph()

    public let level: LevelKind
    public let graph: any RoomGraph
    /// One look per room, indexed by `RoomID.index`.
    public let looks: [RoomLook]
    /// Where the player is. Nil until the first good sample.
    public internal(set) var state: PlayerState?
    public internal(set) var objective: Objective
    /// True once the level is complete. The objective is then `.wander`.
    public internal(set) var completed = false

    let area: PlayArea
    let mode: Mode
    var monitor: SafetyMonitor?
    /// The tracking detector before the monitor exists, so that samples while the grid is waiting are
    /// judged too. Once the level starts, the monitor holds the detector and this is not used again.
    var carried: PositionTrust
    /// The time of the latest sample, in seconds.
    var clock = 0.0
    /// The camera position of the latest sample, in play-area coordinates.
    var position = Vec2.zero
    /// The direction the phone faces, in play-area coordinates.
    var heading = Vec2(1, 0)
    var crossings = 0
    /// Metres walked since the last footstep.
    var footstepDistance = 0.0
    /// Where the player was on the last sample that was not paused. Nil after a pause, so that a
    /// jump back into the room is never counted as walking.
    var lastFreePosition: Vec2?
    /// The grid corner whose pillar note is sounding, if the player is close to it.
    var nearPillar: Vec2?
    var shownMessage: ShownMessage?
    /// Whether the hint is on. The taps that toggle it are read here, so the UI keeps no copy.
    var hintOn = false
    var lantern: Lantern?
    /// Level 2: whether the key was mirrored when it was picked up. Nil until then.
    var mirroredAtPickUp: Bool?
    /// Level 2: whether the lock has refused the key. After that the objective says which way to go.
    var keyRefused = false
    var circuit = PillarCircuit()
    /// Level 3: the room the pillar circuit began in, once part A has closed. The beacon is measured from
    /// here, and the walk home ends here. The start room until then.
    public internal(set) var homeRoom: RoomID
    /// Level 3: set by the fifth door back in the circuit's home room, to the room it closes on. Part A ends
    /// on the next sample, so the fifth door is shown as an objective of its own.
    var closingCircuit: RoomID?
    /// Level 3: the chalk tally for the current circuit, one mark per door.
    var chalk: [Prop] = []
    /// Level 3: the chalk rings round the pillar the walk begins beside, one in each room round it.
    var pillarRings: [Prop] = []
    /// Level 3: the interior pillar the circuit goes round, chosen when the level starts.
    var pillar: Vec2?
    /// Level 3: the room the beacon hangs in, once part B has begun.
    var beaconRoom: RoomID?
    var thread = ThreadTrail(room: RoomID(0), at: .zero)

    /// The tracking detector and the last trusted sample. `carrying` is the detector from the setup or
    /// the level before, so that a jump since then is caught on the first sample of this level.
    public init(level: LevelKind, area: PlayArea, mode: Mode, carrying trust: PositionTrust = PositionTrust()) {
        self.level = level
        self.area = area
        self.mode = mode
        carried = trust
        switch level {
        case .loop:
            graph = TorusGraph()
            looks = [Looks.loop]
        case .flip:
            graph = KleinGraph()
            looks = [Looks.flip]
        case .bent:
            graph = GameSession.bentGraph
            looks = Looks.bent(roomCount: GameSession.bentGraph.roomCount)
        }
        homeRoom = graph.start
        objective = GameSession.firstObjective(level, mode: mode)
    }

    /// The objective a level starts on. Free wandering has one objective, which never changes.
    static func firstObjective(_ level: LevelKind, mode: Mode) -> Objective {
        switch (mode, level) {
        case (.wander, _): .wander
        case (.story, .loop): .putDownLantern
        case (.story, .flip): .pickUpKey
        case (.story, .bent): .circlePillar(doors: 0)
        }
    }

    /// Whether the player has moved the level on from its first objective and has not finished it. Leaving
    /// now would throw that progress away. Free wandering never has progress.
    public var hasProgress: Bool {
        !completed && objective != GameSession.firstObjective(level, mode: mode)
    }

    /// Judges one camera sample and advances the level by what it shows.
    ///
    /// `heading` is the unit direction the phone faces, in play-area coordinates. `actions` are the
    /// taps since the previous sample. While the frame is paused they are ignored.
    public mutating func update(sample: PoseSample, heading: Vec2, peeking: Bool,
                                actions: [PlayerAction]) -> GameFrame {
        clock = sample.time
        position = sample.position
        self.heading = heading
        if monitor == nil {
            let verdict = carried.judge(sample)
            guard verdict == .trusted, let cell = openFloorCell(for: sample) else {
                return waitingFrame(for: sample, verdict: verdict)
            }
            start(in: cell)
        }

        let previous = state
        let safety = monitor!.update(sample, heading: heading, peeking: peeking)
        state = safety.state
        var sounds: [SoundCue] = []
        if let home = closingCircuit, !safety.paused {
            closeCircuit(home: home, sounds: &sounds)
        }
        // The monitor reports a crossing only on a sample that is not paused, so crossings are never ignored.
        if let previous, let edge = safety.crossed {
            crossings += 1
            sounds.append(.door(crossings: crossings))
            doorwayCrossed(from: previous, through: edge, sounds: &sounds)
        }
        trackMovement(paused: safety.paused, sounds: &sounds)
        // Outside the play area the player sees only the live camera, so nothing can be put
        // down, picked up or tried there, even though the monitor does not pause.
        let halted = safety.paused || safety.notice == .outsidePlayArea
        if !halted {
            for action in actions {
                perform(action, sounds: &sounds)
            }
            advanceObjective(sounds: &sounds)
        }
        if threadActive, let here = playerInRoom {
            thread.move(to: here)
        }

        var canAct = false
        if !halted, let state {
            canAct = primaryWouldAct(in: state)
        }
        return GameFrame(safety: safety,
                         objective: objective,
                         message: visibleMessage,
                         props: props(),
                         heldItem: mirroredAtPickUp == nil ? nil : PropKeys.key,
                         compass: compassDirection(),
                         hintAvailable: hintAvailable,
                         hintOn: hintOn,
                         canAct: canAct,
                         sounds: sounds,
                         completed: completed)
    }

    /// The first good sample: the player's room is the graph's start room, in the cell they stand in.
    /// The monitor takes over the tracking detector, which has already judged this sample.
    mutating func start(in cell: GridCell) {
        let initial = PlayerState(room: graph.start, cell: cell)
        monitor = SafetyMonitor(area: area, graph: graph, start: initial, trust: carried)
        thread = ThreadTrail(room: graph.start, at: roomPosition(in: initial))
        if level == .bent, mode == .story {
            let pillar = PillarRing.nearestInteriorPillar(to: position, grid: area.grid, cellSize: area.cellSize)
            self.pillar = pillar
            pillarRings = makePillarRings(from: initial, pillar: pillar)
        }
    }

    /// The tracking detector, wherever the level is: before the start it is the carried one.
    public var trust: PositionTrust {
        monitor?.trust ?? carried
    }

    /// Whether a jump has latched: the grid must be confirmed, or placed again, before the level goes on.
    public var needsRecheck: Bool {
        trust.needsRecheck
    }

    /// The player has confirmed that the grid is still on clear ground. The level goes on from the next sample.
    public mutating func confirmSpace() {
        if monitor != nil {
            monitor?.confirmSpace()
        } else {
            carried.confirm()
        }
    }

    /// How far inside a cell's edges the player must stand for the level to start, in metres. They place the
    /// square from the middle of its near edge, which is on the line between two cells of a 2 by 2 grid. Starting
    /// there, the sway of the hand would walk them in and out of rooms. Our choice.
    static let startInset = 0.25

    /// The cell under a sample that could start the session: the player is well inside it.
    func openFloorCell(for sample: PoseSample) -> GridCell? {
        guard let cell = area.cell(containing: sample.position) else { return nil }
        let local = sample.position - area.centre(of: cell)
        let reach = area.cellSize / 2 - GameSession.startInset
        guard abs(local.x) <= reach, abs(local.y) <= reach, !area.layout.isSolid(local) else { return nil }
        return cell
    }

    /// The frame before the session starts. The live camera is shown and the level waits. `verdict` is
    /// how the tracking detector judged the sample.
    ///
    /// Only a monitor can make a `SafetyOutput`, so a probe monitor judges the sample for its notice,
    /// with a detector of its own, and the tracking verdict then sets the notice and the pause.
    func waitingFrame(for sample: PoseSample, verdict: PositionTrust.Verdict) -> GameFrame {
        let cell = area.cell(containing: sample.position) ?? GridCell(x: 0, y: 0)
        var probe = SafetyMonitor(area: area, graph: graph, start: PlayerState(room: graph.start, cell: cell))
        var safety = probe.update(sample, heading: heading, peeking: false)
        switch verdict {
        case .trusted:
            break
        case .lost(let loss), .held(let loss):
            safety.notice = .trackingLost(loss)
        case .jumped, .latched:
            safety.notice = .checkSpace
        }
        safety.cameraBlend = 1
        safety.paused = true
        return GameFrame(safety: safety, objective: objective, message: nil, props: [], heldItem: nil,
                         compass: nil, hintAvailable: false, hintOn: false,
                         canAct: false, sounds: [], completed: false)
    }

    /// The position of the player in the room they are in: plan coordinates, origin at the room centre.
    var playerInRoom: Vec2? {
        state.map(roomPosition(in:))
    }

    func roomPosition(in state: PlayerState) -> Vec2 {
        state.pose.inverse.apply(position - area.centre(of: state.cell))
    }

    /// The message to show now, if one is still within its time.
    var visibleMessage: GameMessage? {
        guard let shownMessage, clock - shownMessage.time < GameSession.messageDuration else { return nil }
        return shownMessage.message
    }

    /// Footsteps for the distance walked, and the pillar note on arriving at a pillar.
    mutating func trackMovement(paused: Bool, sounds: inout [SoundCue]) {
        if paused {
            lastFreePosition = nil
        } else {
            if let last = lastFreePosition {
                footstepDistance += (position - last).length
                while footstepDistance >= GameSession.footstepLength {
                    footstepDistance -= GameSession.footstepLength
                    sounds.append(.footstep)
                }
            }
            lastFreePosition = position
        }
        let pillar = nearbyPillar
        if let pillar, pillar != nearPillar, !paused {
            sounds.append(.pillar)
        }
        nearPillar = pillar
    }

    /// The grid corner within `pillarRadius` of the player, if there is one. Every grid corner has a
    /// pillar, and corners are a cell apart, so at most one can be this close.
    var nearbyPillar: Vec2? {
        let size = area.cellSize
        let column = min(max((position.x / size).rounded(), 0), Double(area.grid.columns))
        let row = min(max((position.y / size).rounded(), 0), Double(area.grid.rows))
        let corner = Vec2(column * size, row * size)
        return (corner - position).length < GameSession.pillarRadius ? corner : nil
    }

    /// The figure, always present once the session has started, and the level's objects.
    func props() -> [Prop] {
        guard let state else { return [] }
        let facing = state.pose.inverse.apply(heading)
        let figure = Prop(mesh: PropKeys.figure, room: state.room,
                          transform: floorTransform(at: roomPosition(in: state), facing: facing),
                          hiddenInEyeRoom: true)
        guard mode == .story else { return [figure] }
        return [figure] + levelProps()
    }

    /// The unit vector towards the next doorway on the way, if the hint is on.
    func compassDirection() -> Vec2? {
        guard hintOn, let state, let edge = compassEdge(in: state) else { return nil }
        let doorway = area.centre(of: state.cell) + area.layout.doorwayCentre(edge)
        let towards = doorway - position
        guard towards.length > 0 else { return nil }
        return towards * (1 / towards.length)
    }

    /// The doorway the hint points at from `state`. In part A, the next door round the pillar. In part B,
    /// the first door on the shortest route to the beacon while it is sought, and to home once it is found.
    func compassEdge(in state: PlayerState) -> Edge? {
        if case .circlePillar = objective {
            guard let pillar else { return nil }
            return PillarRing.nextDoor(round: pillar, in: state.cell, cellSize: area.cellSize,
                                       arrival: circuit.lastDoor?.opposite)
        }
        guard let goal = compassGoal else { return nil }
        return RoutePlanner.route(from: state, in: graph, grid: area.grid, to: goal)?.first
    }

    /// Where the hint points on the route to the goal in part B. Nil in part A and once the level is done.
    var compassGoal: ((PlayerState) -> Bool)? {
        switch objective {
        case .findBeacon:
            guard let beaconRoom else { return nil }
            return { $0.room == beaconRoom }
        case .returnHome:
            let home = homeRoom
            return { $0.room == home }
        default:
            return nil
        }
    }
}

/// A message and the time it appeared.
struct ShownMessage: Sendable {
    let message: GameMessage
    let time: Double
}

/// Where the lantern was put down: its place in the room, and the cell the player stood in.
struct Lantern: Sendable {
    let position: Vec2
    let cell: GridCell
}

/// The transform that stands a prop on the floor at `point` in room coordinates, turned to face `direction`.
/// Prop meshes face plan east, so a direction of east needs no turn.
func floorTransform(at point: Vec2, facing direction: Vec2) -> Mat4 {
    Mat4.translation(SIMD3(Float(point.x), 0, Float(-point.y)))
        * Mat4.rotationY(Float(atan2(direction.y, direction.x)))
}

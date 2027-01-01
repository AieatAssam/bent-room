import BentAR
import BentLevels
import BentRender
import BentWorld
import Foundation

/// What the play screen shows beside the camera: every word, arrow and button, compared by value so
/// that the view only redraws when one of them changes.
public struct PlayHUD: Equatable, Sendable {
    public var notice: String?
    /// Radians clockwise from straight ahead of the phone to where the player should go.
    public var returnArrow: Double?
    public var objective: String?
    public var message: String?
    /// The verb on the one button, only when the primary action would do something now.
    public var action: String?
    /// Nil hides the hint button. Otherwise whether the hint is on.
    public var hint: Bool?
    /// Radians clockwise from straight ahead of the phone to what the objective names. Nil when the way is hidden,
    /// and while `returnArrow` leads the player back first.
    public var wayArrow: Double?
    /// Offers "Place again": the camera has been relocalising for too long to find the old world.
    public var offersPlaceAgain = false
}

/// Plays one level from camera poses: runs the level for every pose, works out what the screen
/// shows and which rooms the camera sees, and collects the sounds to play.
public struct PlayEngine: Sendable {
    /// Arrows are shown to the nearest 5 degrees. Finer would jitter with the player's hand.
    static let arrowStep = 5 * Double.pi / 180
    /// The edge notice comes on when the camera blend reaches this, as the rooms fade out near the edge.
    /// Our choice: half the fade, so the notice shows while the rooms are still mostly there.
    static let edgeNoticeOn = 0.5
    /// The edge notice goes off only below this, so it does not flicker at the edge of the fade. Our choice.
    static let edgeNoticeOff = 0.3

    public let level: LevelKind
    public let space: PlaySpace
    private var session: GameSession
    private var fade = RoomFade()
    private var sounds: [SoundCue] = []
    /// The latest pose at which the camera could be trusted. The rooms are drawn from it while the
    /// player is displaced, because the eye is outside its room then.
    private var sceneCamera: PoseFrame?
    /// The message on screen and the objective it first came with, so it goes when that objective is over.
    private var messageHold: MessageHold?
    /// How long the camera has been relocalising, in pose time.
    private var relocalising = RelocalisingWatch()
    /// The cell the player is led to before the level starts.
    private var startCell: GridCell?
    /// Whether the edge notice is up. See `showsEdgeNotice`.
    private var edgeNoticeShown = false

    /// What the level reported for the latest pose. Nil before the first pose.
    public private(set) var frame: GameFrame?
    /// The opacity of the virtual rooms, from 0 (only the live camera) to 1 (only the virtual rooms).
    public var opacity: Double { fade.opacity }
    /// What the screen shows. Nil before the first pose.
    public private(set) var hud: PlayHUD?

    public init(level: LevelKind, space: PlaySpace, mode: GameSession.Mode, guided: Bool = false,
                carrying trust: PositionTrust = PositionTrust()) {
        self.level = level
        self.space = space
        session = GameSession(level: level, area: space.area, mode: mode, guided: guided, carrying: trust)
    }

    /// Whether the level has been completed.
    public var completed: Bool { session.completed }
    /// Whether the player has moved the level on and not finished it. See `GameSession.hasProgress`.
    public var hasProgress: Bool { session.hasProgress }

    /// The tracking detector, with the last trusted sample. The next level starts from it.
    public var trust: PositionTrust { session.trust }

    /// Whether a jump has latched, so the grid must be confirmed or placed again before the walk goes on.
    public var needsRecheck: Bool { session.needsRecheck }

    /// The player has confirmed that the square is still on clear ground.
    public mutating func confirmSpace() {
        session.confirmSpace()
    }

    /// Whether the player has been placed in a room yet. Before that the grid is still on the floor.
    public var started: Bool { session.state != nil }

    /// Runs the level for one pose. `peeking` is true while the player holds to see the real room.
    public mutating func update(_ pose: PoseFrame, peeking: Bool, actions: [PlayerAction]) {
        let sample = pose.sample(in: space.frame, floorHeight: space.floorHeight)
        let heading = space.heading(pose)
        let result = session.update(sample: sample, heading: heading, peeking: peeking, actions: actions)
        sounds += result.sounds
        frame = result

        // Any notice but the pace warning means the camera is not in its room, so the view is not trusted.
        let notice = result.safety.notice
        let displaced = notice != nil && notice != .slowDown
        if !displaced {
            sceneCamera = pose
        }
        // Tracking faults and a space to check take the rooms away at once; other notices fade them.
        let cut = notice?.takesRoomsAway == true
        fade.update(cameraBlend: result.safety.cameraBlend, time: pose.time, cut: cut)
        let message = PlayEngine.messageShown(result.message, objective: result.objective, hold: &messageHold)
        let offers = relocalising.update(sample.tracking, at: sample.time)
        edgeNoticeShown = PlayEngine.showsEdgeNotice(blend: result.safety.cameraBlend, wasShown: edgeNoticeShown,
                                                     completed: session.completed)
        if !started, sample.tracking == .normal {
            startCell = PlayEngine.startCell(near: sample.position, in: space.area, current: startCell)
        }
        hud = makeHUD(sample: sample, heading: heading, frame: result, notice: notice, message: message,
                      offersPlaceAgain: offers && notice == .trackingLost(.relocalising))
    }

    /// Returns the sounds since the last call, in the order they started.
    public mutating func takeSounds() -> [SoundCue] {
        defer { sounds = [] }
        return sounds
    }

    /// The scene of the virtual rooms, seen from the newest trusted pose. Nil before the level has started,
    /// and when the rooms are not visible.
    public func scene(projection: Mat4) -> FrameScene? {
        guard let state = session.state, let frame, let camera = sceneCamera, opacity > 0 else { return nil }
        let input = SceneInput(graph: session.graph, state: state, grid: space.area.grid,
                               layout: space.area.layout, looks: session.looks, props: frame.props,
                               cameraToScene: space.cameraToScene(camera, cell: state.cell),
                               projection: projection)
        return SceneBuilder.scene(input)
    }

    /// Every mesh this level can draw, once each, so the renderer can build them before the first frame.
    public var meshKeys: [MeshKey] {
        var keys = [StandardMeshes.doorKey, StandardMeshes.railingKey, PropKeys.figure, PropKeys.guideMarker,
                    PropKeys.guidePath]
        for look in session.looks {
            keys.append(StandardMeshes.roomKey(look.object))
            keys.append(StandardMeshes.signKey(look.glyph))
        }
        switch level {
        case .loop:
            keys.append(PropKeys.lantern)
        case .flip:
            keys += [PropKeys.lock, PropKeys.key, PropKeys.keyStand]
        case .bent:
            keys += (1...PropKeys.maximumChalkCount).map(PropKeys.chalk)
            keys += [PropKeys.beacon, PropKeys.thread, PropKeys.pillarRing]
        }
        var seen = Set<MeshKey>()
        return keys.filter { seen.insert($0).inserted }
    }

    // MARK: The screen

    private func makeHUD(sample: PoseSample, heading: Vec2, frame: GameFrame, notice: SafetyNotice?,
                         message: GameMessage?, offersPlaceAgain: Bool) -> PlayHUD {
        let started = session.state != nil
        var text: String?
        var returnTarget: Vec2?
        if started {
            text = notice.map(Words.notice) ?? (edgeNoticeShown ? Words.edgeOfSpace : nil)
            switch notice {
            case .returnToCell(let cell)?:
                returnTarget = space.area.centre(of: cell)
            case .outsidePlayArea?:
                returnTarget = insideEdge(sample.position)
            default:
                break
            }
        } else {
            // Before the level starts, the walls are not known yet, so "No way through" would be wrong.
            switch notice {
            case nil: text = nil
            case let notice? where notice.takesRoomsAway: text = Words.notice(notice)
            default: text = Words.stepIntoGrid
            }
            // The arrow leads to the cell to stand in.
            if text == nil || text == Words.stepIntoGrid {
                text = Words.stepIntoGrid
                returnTarget = startCell.map(space.area.centre)
            }
        }
        let returnArrow = returnTarget.flatMap { target -> Double? in
            let towards = target - sample.position
            guard towards.length > 0 else { return nil }
            return PlayEngine.clockwiseAngle(from: heading, to: towards)
        }
        return PlayHUD(notice: text,
                       returnArrow: returnArrow,
                       // Before the level starts only the way in is shown, and off the square only the way back.
                       objective: started && !(notice.map { $0 != .slowDown } ?? false) ? Words.objective(frame.objective, next: frame.guide, shown: frame.hintOn, inReach: frame.canAct) : nil,
                       message: message.flatMap(Words.message),
                       action: frame.canAct && notice?.takesRoomsAway != true && !session.needsRecheck
                           ? Words.verb(frame.objective) : nil,
                       hint: frame.hintAvailable && !session.needsRecheck ? frame.hintOn : nil,
                       wayArrow: returnArrow == nil && notice?.takesRoomsAway != true
                           ? frame.compass.map { PlayEngine.clockwiseAngle(from: heading, to: $0) } : nil,
                       offersPlaceAgain: offersPlaceAgain)
    }

    /// Another cell must be nearer than the one the arrow points to by this much, in metres, to take its place.
    /// The player starts midway between two cells, where the arrow would otherwise swing with every sway. Our choice.
    static let startCellPull = 0.2

    /// The cell whose middle is nearest to `position`, keeping to `current` until another is clearly nearer.
    static func startCell(near position: Vec2, in area: PlayArea, current: GridCell?) -> GridCell? {
        func distance(_ cell: GridCell) -> Double { (area.centre(of: cell) - position).length }
        let cells = (0..<area.grid.rows).flatMap { y in (0..<area.grid.columns).map { GridCell(x: $0, y: y) } }
        guard let nearest = cells.min(by: { distance($0) < distance($1) }) else { return nil }
        if let current, distance(nearest) > distance(current) - startCellPull { return current }
        return nearest
    }

    /// The nearest point inside the play area, far enough from the edge to be clear of the boundary fade.
    private func insideEdge(_ point: Vec2) -> Vec2 {
        let margin = SafetyMonitor.boundaryFadeWidth
        return Vec2(min(max(point.x, margin), space.area.width - margin),
                    min(max(point.y, margin), space.area.depth - margin))
    }

    /// Radians clockwise from `heading` to `direction`, both in plan view, to the nearest arrow step.
    static func clockwiseAngle(from heading: Vec2, to direction: Vec2) -> Double {
        let anticlockwise = atan2(heading.cross(direction), heading.dot(direction))
        return (-anticlockwise / arrowStep).rounded() * arrowStep
    }

    /// Whether the edge notice is up: the rooms fade near the edge of the play area, so the fade needs a reason.
    /// It is never up once the level is complete. Any real notice replaces it on the screen.
    static func showsEdgeNotice(blend: Double, wasShown: Bool, completed: Bool) -> Bool {
        guard !completed else { return false }
        if blend >= edgeNoticeOn { return true }
        if blend < edgeNoticeOff { return false }
        return wasShown
    }

    /// A message on screen, with the objective it first came with.
    struct MessageHold: Equatable {
        let message: GameMessage
        let objective: Objective
    }

    /// The message to show now. It is shown only under the objective it first came with, so a message about
    /// the pillars does not stay over the beacon. A new message takes its own objective, so one message
    /// replacing another in the same update is shown. `hold` keeps the message on screen and its objective.
    static func messageShown(_ message: GameMessage?, objective: Objective, hold: inout MessageHold?) -> GameMessage? {
        guard let message else {
            hold = nil
            return nil
        }
        if hold?.message != message {
            hold = MessageHold(message: message, objective: objective)
        }
        return hold?.objective == objective ? message : nil
    }
}

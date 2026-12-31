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
    /// Radians clockwise from straight ahead of the phone to the next doorway on the way home.
    public var compassArrow: Double?
}

/// Plays one level from camera poses: runs the level for every pose, works out what the screen
/// shows and which rooms the camera sees, and collects the sounds to play.
public struct PlayEngine: Sendable {
    /// Arrows are shown to the nearest 5 degrees. Finer would jitter with the player's hand.
    static let arrowStep = 5 * Double.pi / 180
    /// How long "Tracking lost" stays up, and the rooms stay hidden, after tracking returns: long enough to
    /// read the notice and stop walking. In seconds of pose time. Our choice.
    static let trackingLostHold = 1.0

    public let level: LevelKind
    public let space: PlaySpace
    private var session: GameSession
    private var fade = RoomFade()
    private var sounds: [SoundCue] = []
    /// The latest pose at which the camera could be trusted. The rooms are drawn from it while the
    /// player is displaced, because the eye is outside its room then.
    private var sceneCamera: PoseFrame?
    /// The engine keeps its own copy of the hint flag, in step with the taps the session accepts.
    private var hintOn = false
    /// The objective the message on screen was first shown under, so it goes when that objective is over.
    private var messageSince: Objective?
    /// Whether the latest sample lost tracking.
    private var trackingLost = false
    /// The pose time until which the tracking notice is kept after tracking returns. Nil when not held.
    private var trackingHoldEnd: Double?

    /// What the level reported for the latest pose. Nil before the first pose.
    public private(set) var frame: GameFrame?
    /// The opacity of the virtual rooms, from 0 (only the live camera) to 1 (only the virtual rooms).
    public var opacity: Double { fade.opacity }
    /// What the screen shows. Nil before the first pose.
    public private(set) var hud: PlayHUD?

    public init(level: LevelKind, space: PlaySpace, mode: GameSession.Mode) {
        self.level = level
        self.space = space
        session = GameSession(level: level, area: space.area, mode: mode)
    }

    /// Whether the level has been completed.
    public var completed: Bool { session.completed }

    /// Whether the player has been placed in a room yet. Before that the grid is still on the floor.
    public var started: Bool { session.state != nil }

    /// Runs the level for one pose. `peeking` is true while the player holds to see the real room.
    public mutating func update(_ pose: PoseFrame, peeking: Bool, actions: [PlayerAction]) {
        let sample = pose.sample(in: space.frame)
        let heading = space.heading(pose)
        // A tap toggles the hint only in a three-part objective, and only when the level is not paused.
        // The objective cannot change between these two points in the update, so the value read here
        // is the one the session checks.
        let inBentPart = PlayEngine.isBentPart(session.objective)
        let result = session.update(sample: sample, heading: heading, peeking: peeking, actions: actions)
        if inBentPart, !result.safety.paused {
            let taps = actions.filter { $0 == .toggleHint }.count
            if taps % 2 == 1 { hintOn.toggle() }
        }
        sounds += result.sounds
        frame = result

        // A lost sample keeps the notice up. After tracking returns, the notice stays for `trackingLostHold`.
        let lostNow = result.safety.notice == .trackingLost
        if lostNow {
            trackingHoldEnd = nil
        } else if trackingLost {
            trackingHoldEnd = pose.time + PlayEngine.trackingLostHold
        }
        trackingLost = lostNow
        let held = lostNow || (trackingHoldEnd.map { pose.time < $0 } ?? false)
        let notice: SafetyNotice? = held ? .trackingLost : result.safety.notice
        // Any notice but the pace warning means the camera is not in its room, so the view is not trusted.
        let displaced = notice != nil && notice != .slowDown
        if !displaced {
            sceneCamera = pose
        }
        fade.update(cameraBlend: result.safety.cameraBlend, time: pose.time, cut: held)
        let message = PlayEngine.messageShown(result.message, objective: result.objective, since: &messageSince)
        hud = makeHUD(sample: sample, heading: heading, frame: result, notice: notice, message: message)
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
        var keys = [StandardMeshes.doorKey, StandardMeshes.railingKey, PropKeys.figure]
        for look in session.looks {
            keys.append(StandardMeshes.roomKey(look.object))
            keys.append(StandardMeshes.signKey(look.glyph))
        }
        switch level {
        case .loop:
            keys.append(PropKeys.lantern)
        case .flip:
            keys += [PropKeys.lock, PropKeys.key]
        case .bent:
            keys += (1...PropKeys.maximumChalkCount).map(PropKeys.chalk)
            keys += [PropKeys.beacon, PropKeys.thread]
        }
        var seen = Set<MeshKey>()
        return keys.filter { seen.insert($0).inserted }
    }

    // MARK: The screen

    private func makeHUD(sample: PoseSample, heading: Vec2, frame: GameFrame, notice: SafetyNotice?,
                         message: GameMessage?) -> PlayHUD {
        let started = session.state != nil
        var text: String?
        var returnTarget: Vec2?
        if started {
            text = notice.map(Words.notice)
            switch notice {
            case .returnToCell(let cell)?:
                returnTarget = space.area.centre(of: cell)
            case .outsidePlayArea?:
                returnTarget = insideEdge(sample.position)
            default:
                break
            }
        } else {
            // Before the level starts, the walls are not known yet, so "That was a wall" would be wrong.
            switch notice {
            case .trackingLost?: text = Words.trackingLost
            case nil: text = nil
            default: text = Words.stepIntoGrid
            }
        }
        let returnArrow = returnTarget.flatMap { target -> Double? in
            let towards = target - sample.position
            guard towards.length > 0 else { return nil }
            return PlayEngine.clockwiseAngle(from: heading, to: towards)
        }
        return PlayHUD(notice: text,
                       returnArrow: returnArrow,
                       objective: Words.objective(frame.objective),
                       message: message.flatMap(Words.message),
                       action: frame.canAct && notice != .trackingLost ? Words.verb(frame.objective) : nil,
                       hint: PlayEngine.hintVisible(frame.objective) ? hintOn : nil,
                       compassArrow: frame.compass.map { PlayEngine.clockwiseAngle(from: heading, to: $0) })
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

    /// The message to show now. It is shown only under the objective it first came with, so a message about
    /// the pillars does not stay over the beacon. `since` holds that objective while a message is up.
    static func messageShown(_ message: GameMessage?, objective: Objective, since: inout Objective?) -> GameMessage? {
        guard let message else {
            since = nil
            return nil
        }
        if since == nil {
            since = objective
        }
        return since == objective ? message : nil
    }

    /// The hint shows only in the level's search for the beacon and the walk home.
    static func hintVisible(_ objective: Objective) -> Bool {
        switch objective {
        case .findBeacon, .returnHome: true
        default: false
        }
    }

    /// The three-part objectives of level 3, where a tap can toggle the hint.
    static func isBentPart(_ objective: Objective) -> Bool {
        switch objective {
        case .circlePillar, .findBeacon, .returnHome: true
        default: false
        }
    }
}

import BentWorld

/// Why ARKit cannot vouch for the camera pose. Each reason asks something different of the player.
public enum TrackingLoss: CaseIterable, Hashable, Sendable {
    /// Too few details in the picture: the place is too dark or too plain.
    case tooPlain
    /// The device moves too fast for the camera.
    case tooFast
    /// ARKit is still getting to know a new world.
    case starting
    /// ARKit has lost the world and is looking for the place it knew, which needs the camera pointed back there.
    case relocalising
    /// Limited for a reason that ARKit does not give, or that we do not know.
    case limited
    /// There is no pose at all.
    case unavailable
}

/// Whether ARKit can vouch for the camera pose in this sample.
public enum TrackingQuality: Hashable, Sendable {
    case normal
    case lost(TrackingLoss)

    /// Why tracking is lost, or nil while it is good.
    public var loss: TrackingLoss? {
        guard case .lost(let loss) = self else { return nil }
        return loss
    }
}

/// One camera pose, reported by the AR layer in play-area coordinates.
public struct PoseSample: Sendable {
    /// Where the camera is, in metres, in the play area's coordinates.
    public var position: Vec2
    /// How high the camera is above the floor, in metres.
    public var height: Double
    /// Seconds on a clock that only moves forward from one sample to the next.
    public var time: Double
    public var tracking: TrackingQuality

    public init(position: Vec2, height: Double, time: Double, tracking: TrackingQuality) {
        self.position = position
        self.height = height
        self.time = time
        self.tracking = tracking
    }

    /// The distance moved between two samples in three dimensions: across the floor and up or down.
    public func distance(to other: PoseSample) -> Double {
        let across = (position - other.position).length
        let up = height - other.height
        return (across * across + up * up).squareRoot()
    }
}

/// Something the player must be told about, shown over the live camera.
public enum SafetyNotice: Hashable, Sendable {
    /// Walking faster than the pace limit.
    case slowDown
    /// Tracking is not good, with the reason. It stays for a moment after tracking returns.
    case trackingLost(TrackingLoss)
    /// The camera is outside the play area.
    case outsidePlayArea
    /// The position jumped, or came back from a loss far from where it was trusted. The grid may no
    /// longer be where it was, so the player must confirm it, or place the square again.
    case checkSpace
    /// The camera has passed through a wall or pillar, or left its cell. Walk back to this cell.
    case returnToCell(GridCell)

    /// Whether the rooms go at once rather than fade, and the walk's action waits. Tracking is not
    /// trusted, or the space must be checked, so the player must not act on the rooms.
    public var takesRoomsAway: Bool {
        switch self {
        case .trackingLost, .checkSpace: true
        case .slowDown, .outsidePlayArea, .returnToCell: false
        }
    }
}

/// What the monitor decides for one sample.
public struct SafetyOutput: Equatable, Sendable {
    /// 0 shows only the virtual room, 1 shows only the live camera.
    public var cameraBlend: Double
    /// True when the level must not advance.
    public var paused: Bool
    public var notice: SafetyNotice?
    /// The world state after this sample.
    public var state: PlayerState
    /// The physical edge of the doorway crossed on this sample, if the player crossed one.
    public var crossed: Edge?
}

/// Decides, sample by sample, how much of the live camera to show, whether the level
/// may advance, and what notice to give. It is the only thing that moves the player
/// between rooms, and it does so only when the camera walks through an open doorway.
///
/// Every rule comes from section 7 of the brief. Rules are checked in priority order,
/// and the first rule that stops the walk decides the notice and the pause. The
/// camera blend is the largest blend that any rule demands.
public struct SafetyMonitor: Sendable {
    /// A move of more than this between two samples is a tracking fault, not walking. Measured in
    /// three dimensions. Brief section 7: "position jumps more than 30 cm in a frame".
    public static let jumpLimit = 0.30
    /// Within this distance of the play area's edge, the live camera fades in linearly.
    /// Brief section 7: "within 40 cm of the edge, fade to the live camera". This is the least the
    /// fade ever starts, and the fade starts earlier when the player walks outward.
    public static let boundaryFadeWidth = 0.40
    /// The body is this far behind the phone, along its heading. While the player steps backwards, the nearer of
    /// the phone and the body to the edge sets the fade. The brief does not give a figure for the body; this is
    /// our margin.
    public static let bodyReach = 0.40
    /// Moving against the phone's heading faster than this, in metres per second, is stepping backwards, where
    /// the player cannot see the edge they near. Slower is the sway of someone standing. Counting the body at
    /// all times would leave the rooms half faded for a player who stands still in a small square. Our choice.
    public static let backwardSpeed = 0.15
    /// Extra fade width per metre per second of walking outward, so the live camera comes in before
    /// a walker reaches the edge. Half a second is a typical reaction time. Our choice; the brief does
    /// not set it.
    public static let reactionTime = 0.5
    /// Walking faster than this shows the live camera and "Slow down".
    /// Brief section 7: "faster than 1.2 m/s".
    public static let paceLimit = 1.2
    /// Speed is the distance walked over this many seconds. Half a second averages out
    /// hand shake and single-frame noise, while still reacting within a moment. This
    /// value is ours; the brief does not set it.
    public static let paceWindow = 0.5

    private let area: PlayArea
    private let graph: any RoomGraph
    /// The world state: which room fills which cell, and how it is posed.
    public private(set) var state: PlayerState
    /// The tracking and jump detector. It holds the last trusted sample, the hold and the latch.
    public private(set) var trust: PositionTrust
    /// A trusted sample, with where the body was behind the phone.
    private struct Step {
        let sample: PoseSample
        let body: Vec2

        init(_ sample: PoseSample, heading: Vec2) {
            self.sample = sample
            body = SafetyMonitor.body(behind: sample.position, heading: heading)
        }
    }

    /// Trusted samples since the last jump or tracking loss, oldest first. The newest is
    /// the previous sample. The oldest is at or just before the start of the pace window.
    private var history: [Step] = []
    /// True while the camera is off open floor in `state.cell`. It stays true until the
    /// camera is back on open floor there.
    private var displaced = false

    public init(area: PlayArea, graph: any RoomGraph, start: PlayerState, trust: PositionTrust = PositionTrust()) {
        self.area = area
        self.graph = graph
        self.state = start
        self.trust = trust
    }

    /// Judges one camera sample. Samples must arrive in time order, once per frame. `heading` is the
    /// unit direction the phone faces, in play-area coordinates.
    public mutating func update(_ sample: PoseSample, heading: Vec2, peeking: Bool) -> SafetyOutput {
        let previous = history.last?.sample

        // Rules 1 and 2: tracking is limited, or the position jumped or came back from a loss far away.
        // Neither position is trusted, and a jump latches until the player confirms the space.
        switch trust.judge(sample) {
        case .lost(let loss):
            history.removeAll()
            return output(blend: 1, paused: true, notice: .trackingLost(loss))
        case .jumped, .latched:
            history.removeAll()
            return output(blend: 1, paused: true, notice: .checkSpace)
        case .held(let loss):
            // Tracking came back a moment ago. The position is trusted, but nothing advances until the hold ends.
            history.append(Step(sample, heading: heading))
            trimHistory(to: sample.time)
            return output(blend: 1, paused: true, notice: .trackingLost(loss))
        case .trusted:
            break
        }

        history.append(Step(sample, heading: heading))
        trimHistory(to: sample.time)

        // Rule 3: outside the play area. The room stays as it was.
        guard let cell = area.cell(containing: sample.position) else {
            return output(blend: 1, notice: .outsidePlayArea)
        }

        // Rule 5: a walk through an open doorway into the neighbouring cell. It is checked
        // before rule 4 so that the player's cell is updated first. It is never allowed
        // while the previous sample was displaced.
        var crossed: Edge?
        if !displaced, let step = doorwayCrossing(from: previous, to: sample.position, into: cell, heading: heading) {
            state = step.state
            crossed = step.edge
        }

        // Rule 4: walls and pillars aren't real. The camera must be on open floor in
        // `state.cell`. Anywhere else, including a neighbouring cell reached without a
        // legitimate crossing, the camera is displaced and the room does not change.
        let local = sample.position - area.centre(of: state.cell)
        displaced = cell != state.cell || area.layout.isSolid(local)
        if displaced {
            return output(blend: 1, paused: true, notice: .returnToCell(state.cell), crossed: crossed)
        }

        // Rule 6: the boundary fade.
        var blend = boundaryBlend(for: sample.position, heading: heading)
        var notice: SafetyNotice?
        if let speed = walkingSpeed(), speed > SafetyMonitor.paceLimit {
            blend = 1
            notice = .slowDown
        }

        // Rule 7: peek. Touching and holding shows the real room, with no notice.
        if peeking {
            blend = 1
        }

        return output(blend: blend, notice: notice, crossed: crossed)
    }

    /// The player has confirmed that the grid is still on clear ground. The level may go on from the next sample.
    public mutating func confirmSpace() {
        trust.confirm()
        history.removeAll()
    }

    /// Where the body is when the phone is at `position`, facing `heading`.
    private static func body(behind position: Vec2, heading: Vec2) -> Vec2 {
        position - heading * bodyReach
    }

    /// The camera blend for the boundary fade, from the phone's distance to the nearest edge. While the player
    /// steps backwards the body counts too, and the one nearer to an edge sets the fade. The fade is wider by the
    /// outward speed times the reaction time, and never narrower than `boundaryFadeWidth`.
    private func boundaryBlend(for position: Vec2, heading: Vec2) -> Double {
        let velocity = walkingVelocity()
        var nearer = position
        if velocity.dot(heading) < -SafetyMonitor.backwardSpeed {
            let body = SafetyMonitor.body(behind: position, heading: heading)
            if area.distanceInsideBoundary(body) < area.distanceInsideBoundary(position) {
                nearer = body
            }
        }
        let nearest = area.nearestEdge(to: nearer)
        let outwardSpeed = max(0, velocity.dot(nearest.outward))
        let width = SafetyMonitor.boundaryFadeWidth + outwardSpeed * SafetyMonitor.reactionTime
        return min(1, max(0, 1 - nearest.distance / width))
    }

    /// The doorway that the camera has walked through from `previous` into `cell`, if the
    /// walk is legitimate. It must start in `state.cell`, cross the shared side strictly
    /// within the opening, end on open floor in the neighbouring cell, and the door must
    /// be open in the room.
    private func doorwayCrossing(from previous: PoseSample?, to position: Vec2, into cell: GridCell,
                                 heading: Vec2) -> (edge: Edge, state: PlayerState)? {
        guard let previous,
              area.cell(containing: previous.position) == state.cell,
              let edge = Edge.allCases.first(where: { state.cell.stepped($0) == cell }) else {
            return nil
        }
        let centre = area.centre(of: state.cell)
        guard passesOpening(from: previous.position - centre, to: position - centre, through: edge),
              !area.layout.isSolid(position - area.centre(of: cell)),
              let next = state.crossing(edge, in: graph, grid: area.grid) else {
            return nil
        }
        return (edge, next)
    }

    /// Whether the straight line from `start` to `end`, in coordinates centred on the
    /// current cell, crosses the boundary on `edge` strictly within the doorway opening.
    private func passesOpening(from start: Vec2, to end: Vec2, through edge: Edge) -> Bool {
        let outward = edge.direction
        let half = area.layout.halfRoom
        let startDepth = start.dot(outward)
        let endDepth = end.dot(outward)
        // A start exactly on the boundary still belongs to this cell, so the walk may begin there.
        // The end is already known to be in the next cell; the slack only absorbs the rounding
        // of a sample that lands exactly on the boundary.
        guard startDepth <= half, endDepth >= half - RoomLayout.boundarySlack, endDepth > startDepth else { return false }
        let fraction = (half - startDepth) / (endDepth - startDepth)
        let hit = start + (end - start) * fraction
        return abs(hit.dot(edge.rotated(byQuarterTurns: 1).direction)) < area.layout.halfDoorway
    }

    /// The walking speed over the pace window. Nil until the window is full, so that a single frame can
    /// never read as a fast walk. A player who turns on the spot swings either the phone or the point behind
    /// it faster than the pace limit, depending on how far ahead it is held, so the slower of the two counts.
    private func walkingSpeed() -> Double? {
        guard let first = history.first?.sample, let last = history.last?.sample,
              last.time - first.time >= SafetyMonitor.paceWindow else {
            return nil
        }
        var phone = 0.0
        var body = 0.0
        for (a, b) in zip(history, history.dropFirst()) {
            phone += (b.sample.position - a.sample.position).length
            body += (b.body - a.body).length
        }
        return min(phone, body) / (last.time - first.time)
    }

    /// The average velocity over the samples kept, in metres a second. Zero until two samples exist.
    private func walkingVelocity() -> Vec2 {
        guard let first = history.first?.sample, let last = history.last?.sample, last.time > first.time else {
            return .zero
        }
        return (last.position - first.position) * (1 / (last.time - first.time))
    }

    /// Drops samples that are older than the pace window. The newest sample at or before
    /// the window's start is kept, so that the window is always fully measured.
    private mutating func trimHistory(to now: Double) {
        while history.count > 1, history[1].sample.time <= now - SafetyMonitor.paceWindow {
            history.removeFirst()
        }
    }

    private func output(blend: Double, paused: Bool = false, notice: SafetyNotice? = nil,
                        crossed: Edge? = nil) -> SafetyOutput {
        SafetyOutput(cameraBlend: blend, paused: paused, notice: notice, state: state, crossed: crossed)
    }
}

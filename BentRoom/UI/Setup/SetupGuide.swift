import BentAR
import BentWorld

/// The setup screen's logic: it feeds camera poses to `SetupFlow` and estimates the floor, and
/// only lets the player mark and finish the walk while tracking is good.
public struct SetupGuide: Sendable {
    /// Why the walk was started again, or why it could not be finished.
    public enum Problem: Equatable, Sendable {
        /// The walk did not make two sides of a room, so it was not a walk round the space.
        case needsTwoSides
        /// Tracking was lost during the walk and the position jumped when it came back.
        case lostTrack
    }

    private var flow: SetupFlow
    public private(set) var floor = FloorEstimate()
    /// Set when the player confirms the grid: the floor then stops moving, so a plane found later
    /// never moves the rooms under a walking player.
    private var confirmedFloorHeight: Float?
    /// The tracking detector as it stood at confirmation, carried into the level so that the first play
    /// sample is judged against the position the player was confirmed at.
    private var confirmedTrust: PositionTrust?
    /// The latest pose, for the live grid camera.
    private var latestPose: PoseFrame?
    /// Whether the latest pose can be trusted.
    public private(set) var trackingGood = false
    /// The last pose that was trusted, used to tell a jump from walking.
    private var lastTrustedPose: PoseFrame?
    /// Why the walk was last started again or could not be finished. Cleared when the next corner is marked.
    public private(set) var problem: Problem?
    /// Whether the latest pose is relocalising, so the camera must be pointed back at the old place.
    public private(set) var isRelocalising = false
    /// How long the camera has been relocalising, in pose time.
    private var relocalising = RelocalisingWatch()
    /// Whether "Measure again" is offered: relocalising has gone on too long for the old world to be found.
    public private(set) var offersMeasureAgain = false

    public init(level: LevelKind) {
        flow = SetupFlow(level: level)
    }

    /// Starts on the grid of a space kept from an earlier level in the same world. There is no last trusted
    /// position, so the player confirms the grid by eye; the kept floor counts as known.
    public init(level: LevelKind, kept: KeptSpace) {
        flow = SetupFlow(level: level, kept: kept.measured)
        floor = kept.floor
    }

    public var state: SetupFlow.State { flow.state }

    /// Whether the player may confirm the grid. Tracking must be good, and a floor plane must have been
    /// found, so that the grid is not placed on a guessed height.
    public var canConfirm: Bool { trackingGood && floor.hasPlane }

    /// The grid and the camera that sees it, on the live view, in play-area coordinates.
    public var gridCamera: (area: PlayArea, cameraToPlay: Mat4)? {
        guard case .confirmGrid(let area, let frame, _) = flow.state, let latestPose else { return nil }
        let space = PlaySpace(area: area, frame: frame, floorHeight: floor.height)
        return (area, space.cameraToPlay(latestPose))
    }

    /// The line walked so far, in the device's plan coordinates, ending at the player's newest trusted position,
    /// with the camera that sees it. Nil unless the walk is under way, tracking is good, and the line has a length.
    public var walkedPath: (points: [Vec2], cameraToPlan: Mat4)? {
        guard trackingGood, case .walkingEdge = flow.state, let latestPose else { return nil }
        var points = flow.path
        let here = latestPose.planPosition
        if points.last != here {
            points.append(here)
        }
        guard points.count >= 2 else { return nil }
        return (points, PlaySpace.cameraToPlan(latestPose, floorHeight: floor.height))
    }

    /// The play space, once the player has confirmed the grid. Its floor does not move after that.
    public var ready: PlaySpace? {
        guard case .ready(let area, let frame, _) = flow.state, let confirmedFloorHeight else { return nil }
        return PlaySpace(area: area, frame: frame, floorHeight: confirmedFloorHeight)
    }

    /// The tracking detector at confirmation, with the last trusted position in the play space's coordinates.
    public var readyTrust: PositionTrust? {
        confirmedTrust
    }

    /// The space and floor at confirmation, kept for the next level. Nil until the grid is confirmed.
    public private(set) var confirmedKept: KeptSpace?

    /// The measured space, once the walk has made two sides. Nil after a restart.
    public var measured: MeasuredSpace? { flow.measured }

    /// Feeds one camera pose and the planes ARKit reports.
    public mutating func update(_ pose: PoseFrame, planes: [HorizontalPlane]) {
        latestPose = pose
        floor.update(planes: planes, cameraHeight: Self.cameraHeight(pose))
        isRelocalising = pose.tracking == .lost(.relocalising)
        offersMeasureAgain = relocalising.update(pose.tracking, at: pose.time)
        trackingGood = pose.tracking == .normal
        // While tracking is lost the position is not trusted, so the walk pauses. When tracking
        // returns, the pose is compared with the last trusted one in three dimensions, so a jump restarts the walk.
        guard trackingGood else { return }
        let jumped = lastTrustedPose.map { Self.sample(of: $0).distance(to: Self.sample(of: pose)) > SafetyMonitor.jumpLimit }
            ?? false
        lastTrustedPose = pose
        // A jump after the walk makes the grid, or the measured space, no longer match the room.
        if jumped, Self.walkIsDiscardedOnJump(flow.state) {
            flow.restart()
            problem = .lostTrack
            return
        }
        flow.addSample(pose.planPosition)
    }

    /// Marks the corner the player is standing at. Ignored unless tracking is good.
    public mutating func markCorner() {
        guard trackingGood, let latestPose, case .standAtCorner = flow.state else { return }
        floor.markCorner(cameraHeight: Self.cameraHeight(latestPose))
        problem = nil
        lastTrustedPose = latestPose
        flow.markCorner(at: latestPose.planPosition)
    }

    /// Ends the walk. Ignored unless tracking is good. If the walk did not make two sides, the setup
    /// goes back to the corner and says so.
    public mutating func finishWalk() {
        guard trackingGood, case .walkingEdge = flow.state else { return }
        flow.finishWalk()
        if case .standAtCorner = flow.state {
            problem = .needsTwoSides
        }
    }

    /// Chooses one of the levels that fit a measured space that is too small for the requested level.
    public mutating func choose(_ level: LevelKind) {
        flow.choose(level)
    }

    /// The player says the grid is clear. The floor height is kept from this moment. Ignored until `canConfirm`.
    public mutating func confirm() {
        guard canConfirm, case .confirmGrid = flow.state else { return }
        flow.confirmClear()
        if case .ready(_, let frame, _) = flow.state {
            confirmedFloorHeight = floor.height
            confirmedTrust = lastTrustedPose.map {
                PositionTrust(carrying: $0.sample(in: frame, floorHeight: floor.height))
            } ?? PositionTrust()
            confirmedKept = flow.measured.map { KeptSpace(measured: $0, floor: floor) }
        }
    }

    /// Starts the setup again from a corner, after the player says the grid is not clear.
    public mutating func measureAgain() {
        flow.restart()
        confirmedFloorHeight = nil
        confirmedTrust = nil
        problem = nil
    }

    /// Whether a jump in position restarts the setup in this state. Once the corners are marked, or the
    /// grid is drawn, a jump would leave the grid no longer on the room. Before the walk, there is nothing to lose.
    private static func walkIsDiscardedOnJump(_ state: SetupFlow.State) -> Bool {
        switch state {
        case .walkingEdge, .tooSmall, .confirmGrid: true
        case .standAtCorner, .ready: false
        }
    }

    /// The camera's height above the device's origin, which is the floor estimate's input.
    private static func cameraHeight(_ pose: PoseFrame) -> Float {
        pose.cameraToDevice.columns[3].y
    }

    /// The pose in device plan coordinates, for the jump check: the height is the device height, which
    /// does not change with the floor. Plan position and height are both in metres.
    private static func sample(of pose: PoseFrame) -> PoseSample {
        PoseSample(position: pose.planPosition, height: Double(cameraHeight(pose)), time: pose.time,
                   tracking: pose.tracking)
    }
}

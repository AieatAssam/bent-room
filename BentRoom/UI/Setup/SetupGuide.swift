import BentAR
import BentWorld

/// The setup screen's logic: it aims `SetupFlow`'s square with the camera poses, estimates the floor, and
/// only lets the player place and confirm the square while tracking is good.
public struct SetupGuide: Sendable {
    /// What the level starts from, once the player has said the square is clear. It is a copy, so a plane found
    /// later never moves the rooms under a walking player.
    public struct Confirmation: Sendable {
        public let space: PlaySpace
        /// The tracking detector, which judges the level's first sample against the position the player
        /// was confirmed at.
        public let trust: PositionTrust
        /// The square and the floor, for the next level.
        public let kept: KeptSpace
    }

    private let level: LevelKind
    private var flow: SetupFlow
    private var floor: FloorEstimate
    private var heading = SmoothedHeading()
    private var latestPose: PoseFrame?
    /// Why the latest pose cannot be trusted, or nil when it can. A camera that has sent no pose is starting.
    public private(set) var trackingLoss: TrackingLoss? = .starting
    /// Whether a jump in tracking took the square off the ground it was placed on. True until it is placed again.
    public private(set) var trackingJumped = false
    /// The last pose whose tracking was good.
    private var lastTrustedPose: PoseFrame?
    /// The pose that the next one is compared with, to tell a jump from walking. Nil until a pose is trusted.
    private var previousPose: PoseFrame?

    /// A square kept from an earlier level in the same world is shown as placed when `level` fits in it. The
    /// player confirms it by eye, because there is no trusted position yet to judge a jump from.
    public init(level: LevelKind, kept: KeptSpace? = nil) {
        self.level = level
        flow = SetupFlow(level: level, kept: kept?.square)
        if let kept, flow.state != .aiming {
            floor = kept.floor
        } else {
            floor = FloorEstimate()
        }
    }

    public var state: SetupFlow.State { flow.state }
    /// The length of the square's edge while the player aims it, in metres.
    public var side: Double { flow.side }
    public var canShrink: Bool { trackingLoss == nil && flow.canShrink }
    public var canGrow: Bool { trackingLoss == nil && flow.canGrow }

    /// The grid and the camera that sees it, on the live view, in play-area coordinates.
    public var gridCamera: (area: PlayArea, cameraToPlay: Mat4)? {
        guard let space = playSpace, let latestPose else { return nil }
        return (space.area, space.cameraToPlay(latestPose))
    }

    /// The level's play area on the square where it is now, and the floor as it is now known.
    private var playSpace: PlaySpace? {
        guard let square = flow.square, let (area, frame) = playArea(for: level, in: square) else { return nil }
        return PlaySpace(area: area, frame: frame, floorHeight: floor.height)
    }

    /// Feeds one camera pose and the planes ARKit reports.
    public mutating func update(_ pose: PoseFrame, planes: [HorizontalPlane]) {
        latestPose = pose
        trackingLoss = pose.tracking.loss
        heading.update(pose.planHeading, at: pose.time)
        if jumps(to: pose), case .placed = flow.state {
            flow.moveIt()
            trackingJumped = true
        }
        aim()
        floor.update(planes: planes, cameraHeight: pose.cameraToDevice.columns[3].y)
    }

    /// While the square follows the player, moves it, and the guess at the floor, to the latest pose.
    private mutating func aim() {
        guard flow.state == .aiming, let latestPose, let facing = heading.value else { return }
        flow.aim(from: latestPose.planPosition, heading: facing)
        floor.follow(cameraHeight: latestPose.cameraToDevice.columns[3].y)
    }

    /// Whether `pose` is too far from the one before it, in three dimensions, to have been carried there.
    /// Limited poses still follow the player, so each is compared with the last and a walk through them is not
    /// a jump. While ARKit relocalises or has no pose they do not, so the next one is compared with the last
    /// pose that was trusted.
    private mutating func jumps(to pose: PoseFrame) -> Bool {
        switch pose.tracking {
        case .lost(.relocalising), .lost(.unavailable):
            previousPose = lastTrustedPose
            return false
        case .normal, .lost:
            let jumped = previousPose.map { $0.distance(to: pose) > SafetyMonitor.jumpLimit } ?? false
            if pose.tracking == .normal {
                lastTrustedPose = pose
            }
            previousPose = lastTrustedPose == nil ? nil : pose
            return jumped
        }
    }

    public mutating func shrink() {
        flow.shrink()
    }

    public mutating func grow() {
        flow.grow()
    }

    /// Fixes the square to the ground where it is drawn. Ignored unless tracking is good.
    public mutating func place() {
        guard trackingLoss == nil else { return }
        flow.place()
        trackingJumped = false
    }

    /// Lets the square follow the player again.
    public mutating func moveIt() {
        flow.moveIt()
        aim()
    }

    /// The player says the placed square is clear. Nil, and ignored, unless tracking is good.
    public mutating func confirm() -> Confirmation? {
        guard trackingLoss == nil, case .placed(let square) = flow.state, let space = playSpace,
              let latestPose else { return nil }
        flow.confirmClear()
        let sample = latestPose.sample(in: space.frame, floorHeight: space.floorHeight)
        return Confirmation(space: space, trust: PositionTrust(carrying: sample),
                            kept: KeptSpace(square: square, floor: floor))
    }

    /// A new AR world has started, so every position and height from the old one means nothing now. The
    /// square follows the player again, at the size they chose.
    public mutating func forgetWorld() {
        flow.moveIt()
        floor = FloorEstimate()
        heading = SmoothedHeading()
        latestPose = nil
        lastTrustedPose = nil
        previousPose = nil
        trackingLoss = .starting
    }
}

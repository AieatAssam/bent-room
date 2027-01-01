#if canImport(CoreVideo) && canImport(CoreGraphics)
import BentAR
import BentLevels
import BentRender
import BentWorld
import CoreGraphics
import Observation

/// The setup screen: feeds camera poses to `SetupGuide`, says what to do next, and draws the level's square on
/// the live camera. The level is started through `onReady` once the player has confirmed the square is clear.
/// The app supplies the two things that touch the AR world, so that a new world always drops the space kept with it.
@MainActor
@Observable
public final class SetupModel {
    /// What the screen shows: one line of instruction, one line of problem, the square's size, and the buttons.
    /// Compared by value, so the view only redraws when one of them changes.
    public struct Screen: Equatable, Sendable {
        public enum Action: Equatable, Sendable {
            case smaller, larger, place, itsClear, moveIt
        }

        public struct Button: Equatable, Sendable {
            public let title: String
            public let action: Action
            public let enabled: Bool
        }

        /// The row that sets the size of the square.
        public struct Size: Equatable, Sendable {
            /// The length of the square's edge, in words.
            public let side: String
            public let canShrink: Bool
            public let canGrow: Bool
        }

        public let instruction: String?
        public let problem: String?
        /// Nil once the square is placed.
        public let size: Size?
        public let buttons: [Button]
    }

    /// The screen to show now.
    public private(set) var screen: Screen
    /// Set by the app: says each line that changed to VoiceOver, as it happens. A value the view watches could
    /// lose a line, when two poses arrive between two redraws.
    @ObservationIgnored public var onSpeech: ((PlayAnnouncer.Speech) -> Void)?
    @ObservationIgnored private var spokenLines: [String?] = []

    @ObservationIgnored private var guide: SetupGuide
    @ObservationIgnored private let feed: CameraFeed
    @ObservationIgnored private let onReady: (SetupGuide.Confirmation) -> Void
    @ObservationIgnored private let startNewWorld: () -> Void
    @ObservationIgnored private let dropSpace: () -> Void
    /// Whether a new world has been started for the current relocalising. Cleared once tracking is normal again.
    @ObservationIgnored private var startedNewWorld = false

    /// `kept` is a square placed earlier in this world, shown at once when the level fits in it. `startNewWorld`
    /// starts a new AR world, and `dropSpace` forgets the kept space; the app makes both, so they always go together.
    public init(level: LevelKind, kept: KeptSpace? = nil, feed: CameraFeed,
                startNewWorld: @escaping () -> Void, dropSpace: @escaping () -> Void,
                onReady: @escaping (SetupGuide.Confirmation) -> Void) {
        guide = SetupGuide(level: level, kept: kept)
        self.feed = feed
        self.startNewWorld = startNewWorld
        self.dropSpace = dropSpace
        self.onReady = onReady
        screen = SetupModel.screen(for: guide)
    }

    /// Feeds one camera pose, with the planes the feed has found.
    public func receive(_ pose: PoseFrame) {
        var pose = pose
        if pose.tracking == .normal {
            startedNewWorld = false
        }
        // Nothing depends on the old world while the square is not placed, so the player is not sent back to
        // find it: a new one starts, once, and until ARKit catches up its poses are the new world's first.
        if pose.tracking == .lost(.relocalising), guide.state == .aiming {
            if !startedNewWorld {
                beginNewWorld()
            }
            pose.tracking = .lost(.starting)
        }
        let wasPlaced = guide.state != .aiming
        guide.update(pose, planes: feed.horizontalPlanes)
        // A jump took the square off its ground, so the one kept for the next level is wrong too.
        if wasPlaced, guide.state == .aiming {
            dropSpace()
        }
        refresh()
    }

    public func perform(_ action: Screen.Action) {
        switch action {
        case .smaller:
            guide.shrink()
            sayNewSize()
        case .larger:
            guide.grow()
            sayNewSize()
        case .place:
            guide.place()
        case .itsClear:
            if let confirmation = guide.confirm() {
                onReady(confirmation)
            }
        case .moveIt:
            dropSpace()
            // The old world is what cannot be found, so the player is not kept waiting for it.
            if guide.trackingLoss == .relocalising {
                beginNewWorld()
            } else {
                guide.moveIt()
            }
        }
        refresh()
    }

    /// What the stage draws this frame: the camera, with the square on the ground.
    public func content(viewportSize: CGSize) -> StageContent {
        var content = StageContent(backdrop: feed.backdrop(viewportSize: viewportSize) ?? .plain)
        if let grid = guide.gridCamera,
           let projection = feed.projection(viewportSize: viewportSize, near: CameraClip.near, far: CameraClip.far) {
            content.floorGrid = StageContent.FloorGrid(area: grid.area, cameraToPlay: grid.cameraToPlay,
                                                       projection: projection)
        }
        return content
    }

    private func beginNewWorld() {
        startedNewWorld = true
        startNewWorld()
        guide.forgetWorld()
    }

    /// Says the size the player has just changed. It is not one of the lines in `refresh`, which would say it
    /// again each time tracking comes back.
    private func sayNewSize() {
        let side = Words.metres(guide.side)
        if side != screen.size?.side {
            onSpeech?(PlayAnnouncer.Speech(text: side, urgent: false))
        }
    }

    private func refresh() {
        let next = SetupModel.screen(for: guide)
        if next != screen {
            screen = next
        }
        let lines = [next.instruction, next.problem]
        for line in LineSpeech.changed(lines, since: spokenLines) {
            onSpeech?(PlayAnnouncer.Speech(text: line, urgent: false))
        }
        spokenLines = lines
    }

    /// While tracking is not good the reason shows alone. The buttons stay where they are, but all except
    /// "Move it" wait.
    private static func screen(for guide: SetupGuide) -> Screen {
        let tracked = guide.trackingLoss == nil
        switch guide.state {
        case .aiming:
            return Screen(instruction: tracked ? Words.aimSquare : nil,
                          problem: guide.trackingLoss.map(Words.tracking)
                              ?? (guide.trackingJumped ? Words.trackingJumped : nil),
                          size: .init(side: Words.metres(guide.side), canShrink: guide.canShrink, canGrow: guide.canGrow),
                          buttons: [.init(title: Words.placeIt, action: .place, enabled: tracked)])
        case .placed:
            return Screen(instruction: tracked ? Words.confirmQuestion : nil,
                          problem: guide.trackingLoss.map(Words.tracking), size: nil,
                          buttons: [.init(title: Words.itsClear, action: .itsClear, enabled: tracked),
                                    .init(title: Words.moveIt, action: .moveIt, enabled: true)])
        case .ready:
            return Screen(instruction: nil, problem: nil, size: nil, buttons: [])
        }
    }
}
#endif

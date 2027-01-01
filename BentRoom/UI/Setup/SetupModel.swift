#if canImport(CoreVideo) && canImport(CoreGraphics)
import BentAR
import BentLevels
import BentRender
import BentWorld
import CoreGraphics
import Observation

/// The setup screen: feeds camera poses to `SetupGuide`, says what to do next, and draws the grid on the
/// live camera. The level is started through `onReady` once the player has confirmed the space is clear.
/// The app supplies the two things that touch the AR world, so that a new world always drops the space kept with it.
@MainActor
@Observable
public final class SetupModel {
    /// What the screen shows: one line of instruction, one line of problem, and the buttons. Compared by
    /// value, so the view only redraws when one of them changes.
    public struct Screen: Equatable, Sendable {
        public struct Button: Equatable, Sendable {
            public enum Action: Equatable, Sendable {
                case markCorner, finishWalk, itsClear, measureAgain
                /// Play this level, on the grid that fits the space.
                case choose(LevelKind)
            }

            public let title: String
            public let action: Action
            public let enabled: Bool

            public init(title: String, action: Action, enabled: Bool) {
                self.title = title
                self.action = action
                self.enabled = enabled
            }
        }

        public var instruction: String?
        /// A line under the instruction, shown large: the length of each side walked so far.
        public var detail: String?
        public var problem: String?
        public var buttons: [Button]

        public init(instruction: String?, detail: String? = nil, problem: String?, buttons: [Button]) {
            self.instruction = instruction
            self.detail = detail
            self.problem = problem
            self.buttons = buttons
        }
    }

    /// The screen to show now.
    public private(set) var screen: Screen
    /// Set by the app: says each line that changed to VoiceOver, as it happens. A value the view watches could
    /// lose a line, when two poses arrive between two redraws.
    @ObservationIgnored public var onSpeech: ((PlayAnnouncer.Speech) -> Void)?
    @ObservationIgnored private var spokenLines: [String?] = []

    @ObservationIgnored private var guide: SetupGuide
    @ObservationIgnored private let feed: CameraFeed
    @ObservationIgnored private let onReady: (LevelKind, PlaySpace, PositionTrust, KeptSpace) -> Void
    @ObservationIgnored private let startNewWorld: () -> Void
    @ObservationIgnored private let dropSpace: () -> Void
    /// The level the player asked for, used for the "too small" words.
    @ObservationIgnored private let requested: LevelKind
    /// Whether the measured space was there at the last refresh. When it goes, the app drops the space kept with it.
    @ObservationIgnored private var hadMeasured: Bool

    /// `kept` is a space measured earlier in this world, shown at once. `startNewWorld` starts a new AR world,
    /// and `dropSpace` forgets the kept space; the app makes both, so they always go together.
    public init(level: LevelKind, kept: KeptSpace? = nil, feed: CameraFeed,
                startNewWorld: @escaping () -> Void, dropSpace: @escaping () -> Void,
                onReady: @escaping (LevelKind, PlaySpace, PositionTrust, KeptSpace) -> Void) {
        requested = level
        guide = kept.map { SetupGuide(level: level, kept: $0) } ?? SetupGuide(level: level)
        hadMeasured = kept != nil
        self.feed = feed
        self.startNewWorld = startNewWorld
        self.dropSpace = dropSpace
        self.onReady = onReady
        screen = SetupModel.screen(for: guide, requested: level)
    }

    /// Feeds one camera pose, with the planes the feed has found.
    public func receive(_ pose: PoseFrame) {
        guide.update(pose, planes: feed.horizontalPlanes)
        refresh()
    }

    public func perform(_ action: Screen.Button.Action) {
        switch action {
        case .markCorner:
            guide.markCorner()
        case .finishWalk:
            guide.finishWalk()
        case .itsClear:
            guide.confirm()
            if case .ready(_, _, let level) = guide.state, let space = guide.ready, let trust = guide.readyTrust,
               let kept = guide.confirmedKept {
                onReady(level, space, trust, kept)
            }
        case .measureAgain:
            // Once relocalising has run too long, the old world is what cannot be found, so a new one starts
            // and the floor is found again from scratch.
            if guide.offersMeasureAgain {
                startNewWorld()
                guide = SetupGuide(level: requested)
            } else {
                guide.measureAgain()
            }
        case .choose(let level):
            guide.choose(level)
        }
        refresh()
    }

    /// What the stage draws this frame: the camera, with the grid on the floor once there is a walk to draw.
    public func content(viewportSize: CGSize) -> StageContent {
        var content = StageContent(backdrop: feed.backdrop(viewportSize: viewportSize) ?? .plain)
        if let grid = guide.gridCamera,
           let projection = feed.projection(viewportSize: viewportSize, near: CameraClip.near, far: CameraClip.far) {
            content.floorGrid = StageContent.FloorGrid(area: grid.area, cameraToPlay: grid.cameraToPlay,
                                                       projection: projection)
        }
        if let walked = guide.walkedPath,
           let projection = feed.projection(viewportSize: viewportSize, near: CameraClip.near, far: CameraClip.far) {
            content.walkedPath = StageContent.WalkedPath(points: walked.points, cameraToPlan: walked.cameraToPlan,
                                                         projection: projection)
        }
        return content
    }

    private func refresh() {
        // A jump that restarts the walk, or Measure again, leaves no measured space, so the kept one goes too.
        if guide.measured != nil {
            hadMeasured = true
        } else if hadMeasured {
            hadMeasured = false
            dropSpace()
        }
        let next = SetupModel.screen(for: guide, requested: requested)
        if next != screen {
            screen = next
        }
        let lines = [next.instruction, next.problem]
        for line in LineSpeech.changed(lines, since: spokenLines) {
            onSpeech?(PlayAnnouncer.Speech(text: line, urgent: false))
        }
        spokenLines = lines
    }

    private static func screen(for guide: SetupGuide, requested: LevelKind) -> Screen {
        let good = guide.trackingGood
        // While tracking is not good, the one line says so, and the main button waits. No second instruction
        // is shown beside it, except the grid question, which the player must still answer.
        let problem = good ? problemLine(guide.problem) : Words.tracking(guide.isRelocalising ? .relocalising : .limited)
        let instruction: (String) -> String? = { good ? $0 : nil }
        switch guide.state {
        case .standAtCorner:
            return Screen(instruction: instruction(Words.standAtCorner(needing: requested.minimumClearSide)),
                          problem: problem,
                          buttons: [.init(title: Words.atCorner, action: .markCorner, enabled: good)]
                              + measureAgainOffer(guide))
        case .walkingEdge(let sides):
            return Screen(instruction: instruction(Words.walkTwoSides),
                          detail: good ? Words.walkedSides(sides) : nil, problem: problem,
                          buttons: [.init(title: Words.done, action: .finishWalk, enabled: good)]
                              + measureAgainOffer(guide))
        case .tooSmall(let available, let measured):
            var buttons = available.map { fit in
                Screen.Button(title: Words.levelName(fit.level), action: .choose(fit.level), enabled: true)
            }
            buttons.append(.init(title: Words.measureAgainButton, action: .measureAgain, enabled: true))
            return Screen(instruction: instruction(Words.tooSmall(width: measured.width, depth: measured.depth,
                                                                  needed: requested.minimumClearSide,
                                                                  levelsFit: !available.isEmpty)),
                          problem: problem,
                          buttons: buttons)
        case .confirmGrid:
            // The question and its buttons wait for good tracking. Measure again is the one button offered before then.
            guard good else {
                return Screen(instruction: nil, problem: problem, buttons: measureAgainOffer(guide))
            }
            // Until a floor plane is found the grid may sit on the wrong surface, so the player is asked to look down.
            let floorProblem: String? = guide.floor.hasPlane ? problem : Words.pointAtFloor
            return Screen(instruction: Words.confirmQuestion, problem: floorProblem,
                          buttons: [.init(title: Words.itsClear, action: .itsClear, enabled: guide.canConfirm),
                                    .init(title: Words.measureAgainButton, action: .measureAgain, enabled: true)])
        case .ready:
            return Screen(instruction: nil, problem: nil, buttons: [])
        }
    }

    /// "Measure again", offered once relocalising has gone on too long. The states that already have the
    /// button (too small, confirm the grid) show it from their own list.
    private static func measureAgainOffer(_ guide: SetupGuide) -> [Screen.Button] {
        guard guide.offersMeasureAgain else { return [] }
        return [.init(title: Words.measureAgainButton, action: .measureAgain, enabled: true)]
    }

    private static func problemLine(_ problem: SetupGuide.Problem?) -> String? {
        switch problem {
        case .needsTwoSides?: Words.walkNotUnderstood
        case .lostTrack?: Words.lostTrackInWalk
        case nil: nil
        }
    }
}
#endif

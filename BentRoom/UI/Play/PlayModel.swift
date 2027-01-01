#if canImport(CoreVideo) && canImport(CoreGraphics)
import BentAR
import BentLevels
import BentRender
import BentWorld
import CoreGraphics
import Foundation
import Observation

/// One level on the play screen: runs the engine for every camera pose, and says what the stage and the
/// words should show. The app model feeds it poses, so it never hooks the camera itself.
@MainActor
@Observable
public final class PlayModel {
    /// How long the rooms take to bake before "Building the rooms…" is shown. Shorter than this, the
    /// wait is not noticed.
    public static let buildingNoticeDelay: Duration = .milliseconds(500)
    /// The rooms go once no pose has arrived for this long, in seconds of wall time. Poses stop when the
    /// camera stops, and then the rooms would hang where the player last was. A quarter second is a few
    /// dropped frames, so a single late frame does not flicker the rooms. Our choice.
    public static let poseStaleAfter = 0.25
    /// How long the screen must be held to see the real room. A shorter touch is a tap. Our choice.
    public static let peekHold = 0.5
    /// After a long hold ends, a button press this soon is the hold's own release, so it is refused. The
    /// release arrives in the same touch event, well under this. Our choice.
    public static let holdReleaseWindow = 0.1

    public let level: LevelKind
    /// Whether the level began with the way shown, so its end card offers to play it again without.
    public let guided: Bool
    /// The words on the screen. Assigned only when they change, so the view redraws on a change alone.
    public private(set) var hud: PlayHUD?
    /// True once the level is complete. The engine keeps running underneath, since the player may still walk.
    public private(set) var completed = false
    /// True while the "Leave this level?" card is up. Set only by `requestLeave`, and cleared when the level ends.
    public private(set) var confirmingLeave = false
    /// True once the rooms are baked and the level may start. Until then the live camera is all that shows.
    public private(set) var isReady = false
    /// True while the rooms are still baking, and only after the notice delay.
    public private(set) var isBuilding = false
    /// True once a position jump has latched. The view asks the player to confirm the square, or to place it again.
    public private(set) var needsRecheck = false
    /// Why the newest pose cannot be trusted, or nil when it can.
    private var trackingLoss: TrackingLoss?
    /// True while the space can be confirmed: a jump is latched and the newest pose has normal tracking. The
    /// "It's fine" button is enabled by this, since a confirmation made on a lost pose would be meaningless.
    public var canConfirmSpace: Bool { needsRecheck && trackingLoss == nil }
    /// The passing line over the rooms now, or nil. See `PassingLine`.
    public private(set) var passingLine: PassingLine.Line?
    /// Whether the player holds the key. The stage draws it where VoiceOver cannot see it.
    public private(set) var holdsKey = false

    @ObservationIgnored private var engine: PlayEngine
    /// The passing lines for this level start, and their timing in pose time.
    @ObservationIgnored private var passing: PassingLine
    @ObservationIgnored private var announcer = PlayAnnouncer()
    @ObservationIgnored private let feed: CameraFeed
    /// The scripted walk, when the app runs with `-scriptedWalk`. Its taps replace the player's.
    @ObservationIgnored private let script: ScriptedWalk?
    @ObservationIgnored private let playSound: (SoundCue) -> Void
    @ObservationIgnored private let onComplete: (LevelKind) -> Void
    /// Taps made since the last pose. Each is delivered with exactly one pose.
    @ObservationIgnored private var queuedTaps: [PlayerAction] = []
    /// Whether the player is holding the screen to see the real room.
    @ObservationIgnored public private(set) var peeking = false
    /// When the current hold began, on `clock`, while the player is holding the screen.
    @ObservationIgnored private var touchDownAt: Double?
    /// Whether the rooms were on the screen when the current hold began, so the hold may count as a peek.
    @ObservationIgnored private var roomsSeenAtTouch = false
    /// When a long hold was released, on `clock`. Its button action, if any, comes straight after, and is refused once.
    @ObservationIgnored private var longHoldEndedAt: Double?
    /// A press was refused while a long hold was still down. Its release must not refuse a later press.
    @ObservationIgnored private var refusedWhileHolding = false
    /// The poses the engine has seen, counted from the first one: the scripted taps are keyed by this.
    @ObservationIgnored private var poseIndex = 0
    @ObservationIgnored private var reportedCompletion = false
    /// The newest pose, kept even before the rooms are ready, so the grid can be drawn from it.
    @ObservationIgnored private var latestPose: PoseFrame?
    /// The wall time at which the newest pose arrived, on `clock`, or nil before the first.
    @ObservationIgnored private var poseArrivedAt: Double?
    /// The wall time in seconds. Injected so that a test can move it without sleeping.
    @ObservationIgnored private let clock: () -> Double
    /// Set by the app: takes the player back to setup for the same level, to place the square again.
    @ObservationIgnored public var onPlaceAgain: (() -> Void)?
    /// Set by the app: says each line that changed to VoiceOver, as it happens. A value the view watches could
    /// lose a line, when two poses arrive between two redraws.
    @ObservationIgnored public var onSpeech: ((PlayAnnouncer.Speech) -> Void)?

    /// `carrying` is the tracking detector from the setup or the level before, so a jump since then is caught.
    /// `hasPeeked` is true once the player has held the screen in any level, which retires the hold hint.
    public init(level: LevelKind, space: PlaySpace, mode: GameSession.Mode, guided: Bool = false,
                carrying trust: PositionTrust = PositionTrust(), hasPeeked: Bool = false, feed: CameraFeed,
                script: ScriptedWalk? = nil, playSound: @escaping (SoundCue) -> Void,
                onComplete: @escaping (LevelKind) -> Void,
                clock: @escaping () -> Double = { ProcessInfo.processInfo.systemUptime }) {
        self.level = level
        self.guided = guided
        self.feed = feed
        self.script = script
        self.playSound = playSound
        self.onComplete = onComplete
        self.clock = clock
        engine = PlayEngine(level: level, space: space, mode: mode, guided: guided, carrying: trust)
        var lines: [PassingLine.Line] = level == .loop && mode == .story ? [.fromBehind] : []
        if mode == .wander {
            lines.append(.wander)
        }
        if !hasPeeked {
            lines.append(.holdToPeek)
        }
        passing = PassingLine(lines)
    }

    /// The tracking detector, with the last trusted sample. The next level starts from it.
    public var trust: PositionTrust { engine.trust }

    /// Whether leaving now would throw away progress in this level. See `GameSession.hasProgress`.
    public var hasProgress: Bool { engine.hasProgress }

    /// What the player is to do now. Nil before the first pose.
    public var objective: Objective? { engine.frame?.objective }

    /// Leaves the level through `leave`, unless the player has made progress in it. Then the "Leave this level?"
    /// card asks first, and `leave` runs only if the player confirms.
    public func requestLeave(_ leave: () -> Void) {
        guard hasProgress else {
            leave()
            return
        }
        confirmingLeave = true
    }

    /// Whether the "Leave this level?" card is on the screen. It waits while the space must be checked, which
    /// shows its own question alone.
    public var showsLeaveCard: Bool { confirmingLeave && !needsRecheck }

    /// Whether the held key is on the screen. The end card and the leave card come up over its corner and would
    /// cut it in half, so it waits for them. While the space must be checked nothing of the level is drawn.
    public var showsHeldKey: Bool { holdsKey && cardLine == nil && !needsRecheck }

    /// The player chose to stay on the level after the "Leave this level?" card.
    public func keepPlaying() {
        confirmingLeave = false
    }

    /// The player has confirmed that the square is still on clear ground. The level goes on from the next pose.
    public func confirmSpace() {
        guard canConfirmSpace else { return }
        engine.confirmSpace()
        needsRecheck = engine.needsRecheck
    }

    /// The player wants to place the square again. The app routes to setup for this level.
    public func placeAgain() {
        onPlaceAgain?()
    }

    /// The title of "Place again" on the play screen. It warns when placing again would start the level over.
    public var placeAgainTitle: String {
        hasProgress ? Words.placeAgainAndRestart : Words.placeAgain
    }

    /// The words of the play screen's notice. While the space must be checked, the question is replaced by
    /// the reason tracking is poor, for as long as "It's fine" cannot be pressed because of it.
    public var noticeText: String? {
        guard needsRecheck, let trackingLoss else { return hud?.notice }
        return Words.tracking(trackingLoss)
    }

    /// The layout the rooms are drawn in, and the meshes they need. The stage bakes them before the level starts.
    public var layout: RoomLayout { engine.space.area.layout }
    /// The space the level is played on, so the next level can reuse it.
    public var space: PlaySpace { engine.space }
    public var meshKeys: [MeshKey] { engine.meshKeys }

    /// Marks the rooms as baked, so that poses start to reach the engine.
    public func markReady() {
        isReady = true
        isBuilding = false
    }

    /// Shows "Building the rooms…". Only called once the notice delay has passed, and only while the rooms are not ready.
    public func showBuilding() {
        guard !isReady else { return }
        isBuilding = true
        updateSpeech()
    }

    /// The line of the end card or the leave card on the screen now, or nil. VoiceOver says it.
    public var cardLine: String? {
        if showsLeaveCard { return Words.leaveQuestion }
        if completed, !needsRecheck { return Words.endCard(level) }
        return nil
    }

    /// Whether the rooms are on the screen: the rooms are baked and the player has been placed in one.
    public var roomsShowing: Bool { isReady && engine.started }

    /// Runs the level for one pose. Poses before the rooms are ready never reach the engine, so a level
    /// cannot start while the player is still looking at the bare camera.
    public func receive(_ pose: PoseFrame) {
        latestPose = pose
        poseArrivedAt = clock()
        guard isReady else { return }
        let actions = script?.actions(at: poseIndex) ?? takeQueuedTaps()
        poseIndex += 1
        engine.update(pose, peeking: peeking, actions: actions)
        needsRecheck = engine.needsRecheck
        if pose.tracking.loss != trackingLoss {
            trackingLoss = pose.tracking.loss
        }
        for cue in engine.takeSounds() {
            playSound(cue)
        }
        if engine.hud != hud {
            hud = engine.hud
        }
        if engine.completed, !reportedCompletion {
            reportedCompletion = true
            completed = true
            confirmingLeave = false
            onComplete(level)
        }
        if roomsShowing {
            let blocked = hud?.message != nil || hud?.notice != nil || needsRecheck || completed || confirmingLeave
            passing.update(time: pose.time, blocked: blocked)
            syncPassingLine()
        }
        updateSpeech()
        let holds = engine.frame?.heldItem != nil
        if holds != holdsKey {
            holdsKey = holds
        }
    }

    private func updateSpeech() {
        let batch = announcer.speech(notice: noticeText, objective: hud?.objective, message: hud?.message,
                                     passing: passingLine.map(Words.passingLine), card: cardLine,
                                     building: isBuilding ? Words.building : nil)
        for line in batch {
            onSpeech?(line)
        }
    }

    private func syncPassingLine() {
        if passing.visible != passingLine {
            passingLine = passing.visible
        }
    }

    /// Queues one tap for the next pose.
    public func tap(_ action: PlayerAction) {
        queuedTaps.append(action)
    }

    /// Records whether the player is holding the screen to see the real room. Returns true when this release
    /// ends a hold of `peekHold` while the rooms were showing, so the player has peeked.
    @discardableResult
    public func setPeeking(_ peeking: Bool) -> Bool {
        if peeking {
            guard !self.peeking else { return false }
            self.peeking = true
            touchDownAt = clock()
            roomsSeenAtTouch = roomsShowing && engine.opacity > 0
            return false
        }
        guard self.peeking else { return false }
        self.peeking = false
        let held = clock() - (touchDownAt ?? clock())
        touchDownAt = nil
        guard held >= PlayModel.peekHold else { return false }
        if refusedWhileHolding {
            refusedWhileHolding = false
        } else {
            longHoldEndedAt = clock()
        }
        if roomsSeenAtTouch {
            passing.retire(.holdToPeek)
            syncPassingLine()
        }
        return roomsSeenAtTouch
    }

    /// Runs a button's action unless the touch was a long hold. Buttons act on release, so a hold to see the
    /// room would otherwise also press the button under the finger. Activations with no touch, such as
    /// VoiceOver's, are not held back once the hold is over.
    public func press(_ action: () -> Void) {
        if let touchDownAt, clock() - touchDownAt >= PlayModel.peekHold {
            refusedWhileHolding = true
            return
        }
        if let ended = longHoldEndedAt {
            longHoldEndedAt = nil
            if clock() - ended < PlayModel.holdReleaseWindow { return }
        }
        action()
    }

    /// What the stage draws this frame, for a view of `viewportSize` points. Never nil: without a camera
    /// picture the stage shows a plain backdrop with the rooms hidden, so the last picture is never kept.
    public func content(viewportSize: CGSize) -> StageContent {
        guard let backdrop = feed.backdrop(viewportSize: viewportSize) else {
            var content = StageContent(backdrop: .plain)
            content.sceneOpacity = 0
            return content
        }
        var content = StageContent(backdrop: backdrop)
        guard let projection = feed.projection(viewportSize: viewportSize, near: CameraClip.near,
                                               far: CameraClip.far) else {
            content.sceneOpacity = 0
            return content
        }
        // Until the player is placed in a room, the grid stays on the floor, so the player can see
        // which square they are in. A jump that latched after that puts it back, to be checked.
        // Off the square it is shown too, so that there is something to step back into.
        let offTheSquare = engine.frame?.safety.notice == .outsidePlayArea
        if !engine.started || needsRecheck || offTheSquare, let latestPose {
            content.floorGrid = StageContent.FloorGrid(area: engine.space.area,
                                                       cameraToPlay: engine.space.cameraToPlay(latestPose),
                                                       projection: projection)
        }
        // With no pose for a while the camera has stopped, so the rooms would be drawn from where the player was.
        let fresh = poseArrivedAt.map { clock() - $0 < PlayModel.poseStaleAfter } ?? false
        guard isReady, fresh, !needsRecheck, let scene = engine.scene(projection: projection) else {
            content.sceneOpacity = 0
            return content
        }
        content.scene = scene
        content.sceneOpacity = engine.opacity
        content.heldItem = showsHeldKey ? engine.frame?.heldItem : nil
        return content
    }

    private func takeQueuedTaps() -> [PlayerAction] {
        defer { queuedTaps = [] }
        return queuedTaps
    }
}
#endif

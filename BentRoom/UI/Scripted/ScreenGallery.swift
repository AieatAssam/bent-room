#if DEBUG
#if canImport(Metal) && canImport(CoreVideo) && canImport(CoreGraphics) && canImport(AVFoundation)
import BentAR
import BentLevels
import BentWorld
import CoreGraphics
import Foundation

/// Every screen of the app, each reached through the app's own routes, so that the layout can be photographed
/// on any simulator (`Tools/screens.sh`). Launch with `-screen <case>`, and `-guideOff` to
/// see the levels with the way hidden. Debug builds only.
///
/// The cases are in play order: the start, then Loop, Flip and Bent, then free wandering, then Mirror Hands.
public enum ScreenGallery: String, CaseIterable {
    case firstRun, tour1, tour2, tour3, tour4, levels, levelsFinished, cameraDenied, cameraUnsupported
    case setupPlace, setupConfirm, setupTrackingLost, setupMoved, playPlaced
    case playStart, playFindLantern, playLanternAgain, playPassing, endLoop, playNotice, playRecheck, playRelocalising
    case playPickUpKey, playKey, playPassMirror, playMirrorDoor, playRetryLock, playLeave
    case playCircle0, playCircle1, playDifferentPillar, playCircle3, playFourTurns, playFiveDoors
    case playFindBeacon, playReturnHome, endBent, wander
    case mirrorHands, mirrorHandsAgain

    /// The case named by `-screen <case>` in the launch arguments, if there is one.
    public static func screen(arguments: [String]) -> ScreenGallery? {
        guard let flag = arguments.firstIndex(of: "-screen"), arguments.indices.contains(flag + 1) else {
            return nil
        }
        return ScreenGallery(rawValue: arguments[flag + 1])
    }

    /// A suite of its own, cleared at each launch, so that the app's real progress is never read or written.
    private static let defaultsSuite = "ScreenGallery"
    /// The frames of the scripted walk fed before a play state: two seconds, enough for the engine to place the player.
    private static let settledFrames = 120
    /// When, in real seconds after launch, a message or a passing line is first shown. Its time counts in pose time,
    /// which a paced feed sends in real time: shown at six seconds, it is still up when the pictures are taken at eight.
    private static let showsAt = 6.0
    /// How long the gallery waits for the app to start or the rooms to bake, in steps of `waitStep`.
    private static let waitStep: Duration = .milliseconds(10)
    private static let maxWaitSteps = 1000

    /// The side of the square each level is set up on: its grid's cells at the size the level starts at.
    private static func startingSide(_ level: LevelKind) -> Double {
        Double(level.gridSide) * level.startingCell
    }

    /// Long enough for a message to leave the screen. Its time counts in pose time, so the next frame is sent later.
    private static let messageWait = GameSession.messageDuration + 1

    /// The app for this case. Once `start()` has run, the gallery reaches the case's state in the background.
    @MainActor public func makeApp() -> AppModel {
        let app = buildApp(paced: true)
        Task { @MainActor in
            await self.reach(app)
            self.followArrow(app)
        }
        return app
    }

    /// The app for this case on a cleared suite. An unpaced feed sends poses only when `reach` does.
    @MainActor func buildApp(paced: Bool) -> AppModel {
        let defaults = UserDefaults(suiteName: ScreenGallery.defaultsSuite)!
        defaults.removePersistentDomain(forName: ScreenGallery.defaultsSuite)
        let progress = ProgressStore(defaults: defaults)
        if self != .firstRun && tourCard == nil {
            progress.markFirstRunSeen()
        }
        if self == .levelsFinished || self == .wander {
            for level in [LevelKind.loop, .flip, .bent] {
                progress.complete(level)
            }
        }
        if ProcessInfo.processInfo.arguments.contains("-guideOff") {
            progress.guideOn = false
        }
        let feed = GalleryFeed(problem: problem, paced: paced)
        return AppModel(feed: feed, progress: progress)
    }

    /// The card of the tour this case shows, if it shows one. The tour is reached through the first run's note.
    var tourCard: TourCard? {
        switch self {
        case .tour1: .walking
        case .tour2: .square
        case .tour3: .edge
        case .tour4: .note
        default: nil
        }
    }

    /// The camera problem this case shows, if it shows one.
    private var problem: CameraProblem? {
        switch self {
        case .cameraDenied: .denied
        case .cameraUnsupported: .unsupported
        default: nil
        }
    }

    /// Turns the camera on the spot to where the arrow points, as a player does, so the picture shows what the
    /// words speak of. Steps whose pictures are of the moment before the turn stay as they are.
    @MainActor private func followArrow(_ app: AppModel) {
        guard let play = ScreenGallery.play(app), !play.completed, self != .playKey, self != .playLeave,
              let feed = app.feed as? GalleryFeed else { return }
        // The words say "Look down" at a thing in reach, which stands or lies below the picture.
        let below = (play.hud?.action != nil && play.objective != .putDownLantern) || play.hud?.objective == Words.lanternAgain
        let angle = play.hud?.wayArrow
        guard below || angle != nil else { return }
        feed.turn(clockwise: angle ?? 0, down: below ? 0.5 : 0)
    }

    /// Drives the app from its first screen to this case's state. Returns once the steps are done, or
    /// when the app does not start or the rooms do not bake.
    @MainActor func reach(_ app: AppModel) async {
        guard let feed = app.feed as? GalleryFeed,
              await ScreenGallery.waitUntil({ app.route != nil }) else { return }
        switch self {
        case .firstRun, .levels, .levelsFinished:
            break
        case .tour1, .tour2, .tour3, .tour4:
            // The first run's note, then OK, which opens the tour on its first card.
            app.dismissFirstRun()
            guard let card = tourCard, case .tour(let tour)? = app.route else { return }
            for _ in 1..<card.number {
                tour.next()
            }
        case .cameraDenied, .cameraUnsupported:
            app.chooseLevel(.loop, mode: .story)
        case .setupPlace:
            app.chooseLevel(.loop, mode: .story)
            feed.emit(GalleryPoses.pose(at: .zero))
        case .setupConfirm:
            app.chooseLevel(.loop, mode: .story)
            guard let setup = ScreenGallery.setup(app) else { return }
            ScreenGallery.place(setup, feed: feed, side: ScreenGallery.startingSide(.loop))
        case .setupTrackingLost:
            app.chooseLevel(.loop, mode: .story)
            feed.emit(GalleryPoses.pose(at: .zero))
            feed.emit(GalleryPoses.pose(at: .zero, tracking: .lost(.tooPlain)))
        case .setupMoved:
            app.chooseLevel(.loop, mode: .story)
            guard let setup = ScreenGallery.setup(app) else { return }
            let placed = ScreenGallery.place(setup, feed: feed, side: ScreenGallery.startingSide(.loop))
            feed.emit(GalleryPoses.shifted(placed, east: 0.5))
        case .playPlaced:
            // The square is confirmed, and the player still stands at the middle of its near edge.
            app.chooseLevel(.loop, mode: .story)
            guard let setup = ScreenGallery.setup(app) else { return }
            ScreenGallery.place(setup, feed: feed, side: ScreenGallery.startingSide(.loop))
            setup.perform(.itsClear)
        case .playStart:
            // The lantern is in hand, and the player has not yet put it down.
            guard let walk = await ScreenGallery.openLevel(.loop, app: app, feed: feed),
                  let play = ScreenGallery.play(app),
                  let putDown = ScreenGallery.tapIndex(walk, .primary) else { return }
            ScreenGallery.feedScripted(walk, play: play, feed: feed, upTo: putDown)
        case .playFindLantern:
            // The lantern has just been put down, and the player has not yet walked away.
            guard let walk = await ScreenGallery.openLevel(.loop, app: app, feed: feed),
                  let play = ScreenGallery.play(app),
                  let putDown = ScreenGallery.tapIndex(walk, .primary) else { return }
            ScreenGallery.feedScripted(walk, play: play, feed: feed, upTo: putDown + 1)
        case .playLanternAgain:
            // One doorway on, the player is in the lantern's room again.
            guard let walk = await ScreenGallery.openLevel(.loop, app: app, feed: feed),
                  let play = ScreenGallery.play(app) else { return }
            ScreenGallery.feedScripted(walk, play: play, feed: feed,
                                       until: { play.hud?.objective == Words.lanternAgain })
        case .playPassing:
            guard let walk = await ScreenGallery.openLevel(.loop, app: app, feed: feed),
                  let play = ScreenGallery.play(app) else { return }
            await feed.hold(untilLaunchPlus: ScreenGallery.showsAt)
            // The walk goes on until the passing line shows, then a paced feed keeps the camera still there.
            ScreenGallery.feedScripted(walk, play: play, feed: feed, until: { play.passingLine != nil })
        case .endLoop:
            guard let walk = await ScreenGallery.openLevel(.loop, app: app, feed: feed),
                  let play = ScreenGallery.play(app) else { return }
            ScreenGallery.feedScripted(walk, play: play, feed: feed, until: { play.completed })
        case .playNotice:
            guard let walk = await ScreenGallery.openLevel(.loop, app: app, feed: feed) else { return }
            // Walks west, out of the play area, and stays there.
            let start = walk.poses[0].planPosition
            for pose in GalleryPoses.walk(from: start, to: Vec2(-0.6, start.y)) {
                feed.emit(pose)
            }
        case .playRecheck:
            guard let walk = await ScreenGallery.openLevel(.loop, app: app, feed: feed),
                  let play = ScreenGallery.play(app) else { return }
            ScreenGallery.feedScripted(walk, play: play, feed: feed, upTo: ScreenGallery.settledFrames)
            feed.emit(GalleryPoses.shifted(walk.poses[ScreenGallery.settledFrames - 1], east: 0.5))
        case .playRelocalising:
            guard let walk = await ScreenGallery.openLevel(.loop, app: app, feed: feed),
                  let play = ScreenGallery.play(app) else { return }
            ScreenGallery.feedScripted(walk, play: play, feed: feed, upTo: ScreenGallery.settledFrames)
            let lost = GalleryPoses.pose(at: walk.poses[ScreenGallery.settledFrames - 1].planPosition,
                                         tracking: .lost(.relocalising))
            feed.emit(lost)
            // Eleven seconds of pose time later the camera is still relocalising, so Place again is offered.
            feed.emit(lost, waited: 11)
        case .playPickUpKey:
            // The level has just begun, and the player stands at the start, before going to the key.
            guard let walk = await ScreenGallery.openLevel(.flip, app: app, feed: feed),
                  let play = ScreenGallery.play(app) else { return }
            ScreenGallery.feedScripted(walk, play: play, feed: feed, upTo: ScreenGallery.settledFrames)
        case .playKey:
            guard let walk = await ScreenGallery.openLevel(.flip, app: app, feed: feed),
                  let play = ScreenGallery.play(app) else { return }
            ScreenGallery.feedScripted(walk, play: play, feed: feed, until: { play.holdsKey })
        case .playPassMirror:
            // The key was tried at the lock and refused. The player has not yet gone through the door.
            guard let walk = await ScreenGallery.openLevel(.flip, app: app, feed: feed),
                  let play = ScreenGallery.play(app),
                  let refused = ScreenGallery.tapIndex(walk, .primary, nth: 2) else { return }
            ScreenGallery.feedScripted(walk, play: play, feed: feed, upTo: refused + 1)
        case .playMirrorDoor:
            // The player has just gone through the mirroring door, and the next try is due.
            guard let walk = await ScreenGallery.openLevel(.flip, app: app, feed: feed),
                  let play = ScreenGallery.play(app) else { return }
            ScreenGallery.feedScripted(walk, play: play, feed: feed,
                                       until: { play.objective == .retryLock })
        case .playRetryLock:
            // The player stands at the lock, before the second try.
            guard let walk = await ScreenGallery.openLevel(.flip, app: app, feed: feed),
                  let play = ScreenGallery.play(app),
                  let retry = ScreenGallery.tapIndex(walk, .primary, nth: 3) else { return }
            ScreenGallery.feedScripted(walk, play: play, feed: feed, upTo: retry)
        case .playLeave:
            guard let walk = await ScreenGallery.openLevel(.flip, app: app, feed: feed),
                  let play = ScreenGallery.play(app) else { return }
            ScreenGallery.feedScripted(walk, play: play, feed: feed, until: { play.holdsKey })
            play.requestLeave { app.showLevels() }
        case .playCircle0:
            // Bent begins at the pillar, with no door walked yet.
            guard let walk = await ScreenGallery.openLevel(.bent, app: app, feed: feed),
                  let play = ScreenGallery.play(app) else { return }
            ScreenGallery.feedScripted(walk, play: play, feed: feed, upTo: ScreenGallery.settledFrames)
        case .playCircle1:
            guard let walk = await ScreenGallery.openLevel(.bent, app: app, feed: feed),
                  let play = ScreenGallery.play(app) else { return }
            ScreenGallery.feedScripted(walk, play: play, feed: feed,
                                       until: { play.objective == .circlePillar(doors: 1) })
        case .playDifferentPillar:
            // Two doors round the pillar, then back through the second door: not the next turn, so the count starts again.
            guard await ScreenGallery.openLevel(.bent, app: app, feed: feed) != nil else { return }
            await feed.hold(untilLaunchPlus: ScreenGallery.showsAt)
            let legs: [Vec2] = [Vec2(1.0, 1.5), Vec2(0.5, 1.5), Vec2(0.5, 1.0), Vec2(0.5, 0.5),
                                Vec2(0.5, 1.0), Vec2(0.5, 1.5)]
            var from = Vec2(1.5, 1.5)
            for to in legs {
                for pose in GalleryPoses.walk(from: from, to: to) {
                    feed.emit(pose)
                }
                from = to
            }
        case .playCircle3:
            guard let walk = await ScreenGallery.openLevel(.bent, app: app, feed: feed),
                  let play = ScreenGallery.play(app) else { return }
            ScreenGallery.feedScripted(walk, play: play, feed: feed,
                                       until: { play.objective == .circlePillar(doors: 3) })
        case .playFourTurns:
            guard let walk = await ScreenGallery.openLevel(.bent, app: app, feed: feed),
                  let play = ScreenGallery.play(app) else { return }
            await feed.hold(untilLaunchPlus: ScreenGallery.showsAt)
            ScreenGallery.feedScripted(walk, play: play, feed: feed,
                                       until: { play.hud?.message == Words.message(.fourTurnsNotHome) })
        case .playFiveDoors:
            guard let walk = await ScreenGallery.openLevel(.bent, app: app, feed: feed),
                  let play = ScreenGallery.play(app) else { return }
            await feed.hold(untilLaunchPlus: ScreenGallery.showsAt)
            ScreenGallery.feedScripted(walk, play: play, feed: feed,
                                       until: { play.hud?.message == Words.message(.fiveDoorsHome) })
        case .playFindBeacon:
            // Home again, and the circuit closed. The five-doors message has gone.
            guard let walk = await ScreenGallery.openLevel(.bent, app: app, feed: feed),
                  let play = ScreenGallery.play(app) else { return }
            let last = ScreenGallery.feedScripted(walk, play: play, feed: feed,
                                                  until: { play.objective == .findBeacon })
            feed.emit(last, waited: ScreenGallery.messageWait)
        case .playReturnHome:
            guard let walk = await ScreenGallery.openLevel(.bent, app: app, feed: feed),
                  let play = ScreenGallery.play(app) else { return }
            ScreenGallery.feedScripted(walk, play: play, feed: feed,
                                       until: { play.objective == .returnHome })
        case .endBent:
            guard let walk = await ScreenGallery.openLevel(.bent, app: app, feed: feed),
                  let play = ScreenGallery.play(app) else { return }
            ScreenGallery.feedScripted(walk, play: play, feed: feed, until: { play.completed })
        case .wander:
            // Bent is finished, and the player goes on wandering on the same space.
            guard let walk = await ScreenGallery.openLevel(.bent, app: app, feed: feed),
                  let play = ScreenGallery.play(app) else { return }
            let last = ScreenGallery.feedScripted(walk, play: play, feed: feed, until: { play.completed })
            app.wander(after: play)
            // The new play screen takes poses once its rooms have baked, then starts after a settled stretch of pose.
            guard let wandering = ScreenGallery.play(app), await ScreenGallery.waitUntil({ wandering.isReady }) else { return }
            for _ in 0..<ScreenGallery.settledFrames {
                feed.emit(last)
            }
        case .mirrorHands:
            app.openMirrorHands()
            feed.emit(GalleryPoses.pose(at: Vec2(1, 1)))
        case .mirrorHandsAgain:
            app.openMirrorHands()
            feed.emit(GalleryPoses.pose(at: Vec2(1, 1)))
            for pose in GalleryPoses.walk(from: Vec2(1, 1), to: Vec2(2, 1)) {
                feed.emit(pose)
            }
            feed.emit(GalleryPoses.pose(at: Vec2(2, 1)))
        }
    }

    /// Chooses `level`, places its square, walks to the scripted start and confirms the square.
    /// Returns the level's scripted walk once the rooms are baked, or nil when the app does not get there.
    @MainActor private static func openLevel(_ level: LevelKind, app: AppModel, feed: GalleryFeed) async -> ScriptedWalk? {
        let walk = ScriptedWalk(level: level)
        app.chooseLevel(level, mode: .story)
        guard let setup = setup(app) else { return nil }
        let placed = place(setup, feed: feed, side: walk.space.area.width)
        // The scripted walk starts in the room, so the player walks there first.
        for pose in GalleryPoses.walk(from: placed.planPosition, to: walk.poses[0].planPosition) {
            feed.emit(pose)
        }
        setup.perform(.itsClear)
        guard let play = play(app), await waitUntil({ play.isReady }) else { return nil }
        return walk
    }

    /// Places a square of `side` metres with its near left corner at the origin and its edges along the plan axes,
    /// so that the play area's coordinates are the scripted walk's own. Returns the pose it was placed from.
    @MainActor @discardableResult
    private static func place(_ setup: SetupModel, feed: GalleryFeed, side: Double) -> PoseFrame {
        let pose = GalleryPoses.pose(at: Vec2(side / 2, 0))
        feed.emit(pose)
        while setup.screen.size?.side != Words.metres(side), setup.screen.size?.canGrow == true {
            setup.perform(.larger)
        }
        setup.perform(.place)
        return pose
    }

    /// Sends the scripted walk's poses from its first, with its taps, until `upTo` poses or until `done` says stop.
    /// The walk's own tap on "Show way" is left out: the switch on the level list decides what these pictures show.
    /// Returns the last pose sent.
    @MainActor @discardableResult
    private static func feedScripted(_ walk: ScriptedWalk, play: PlayModel, feed: GalleryFeed,
                                     upTo count: Int = .max,
                                     until done: () -> Bool = { false }) -> PoseFrame {
        var last = walk.poses[0]
        for index in walk.poses.indices where index < count {
            for action in walk.actions(at: index) where action != .toggleHint {
                play.tap(action)
            }
            last = walk.poses[index]
            feed.emit(last)
            if done() {
                break
            }
        }
        return last
    }

    /// The sample index of the `nth` tap of `action` in the walk, counted from 1. Nil when the walk makes fewer taps.
    private static func tapIndex(_ walk: ScriptedWalk, _ action: PlayerAction, nth: Int = 1) -> Int? {
        var seen = 0
        for index in walk.poses.indices where walk.actions(at: index).contains(action) {
            seen += 1
            if seen == nth {
                return index
            }
        }
        return nil
    }

    @MainActor private static func setup(_ app: AppModel) -> SetupModel? {
        guard case .setup(let setup)? = app.route else { return nil }
        return setup
    }

    @MainActor private static func play(_ app: AppModel) -> PlayModel? {
        guard case .play(let play)? = app.route else { return nil }
        return play
    }

    /// Waits, in short steps, until `condition` holds. False when it does not hold within ten seconds.
    @MainActor private static func waitUntil(_ condition: () -> Bool) async -> Bool {
        for _ in 0..<maxWaitSteps where !condition() {
            try? await Task.sleep(for: waitStep)
        }
        return condition()
    }
}

/// The camera feed of the gallery. It sends each pose it is given, then keeps sending the last one at 60 a
/// second with the time moving on, as a still phone does: the rooms hide once the poses stop.
@MainActor
private final class GalleryFeed: CameraFeed {
    /// One frame of the camera, in seconds.
    private static let frameInterval = 1 / ScriptedPlayer.frameRate
    /// The vertical field of view of the gallery camera, in radians: 60 degrees, as the scripted camera.
    private static let verticalFieldOfView = Float.pi / 3

    var onFrame: ((PoseFrame) -> Void)?
    var onProblem: ((CameraProblem) -> Void)?
    /// One floor of 4 square metres, at the height the walks are made over.
    var horizontalPlanes: [HorizontalPlane] = [HorizontalPlane(height: 0, area: 4)]
    private let problem: CameraProblem?
    private let paced: Bool
    /// The newest pose sent, with the time it was sent at. Nil before the first.
    private var last: PoseFrame?
    private var timer: Task<Void, Never>?

    /// `problem` is reported when the camera starts. An unpaced feed sends nothing until it is told to.
    init(problem: CameraProblem?, paced: Bool) {
        self.problem = problem
        self.paced = paced
    }

    /// Turns the camera on the spot, a few degrees a frame, as a player turns, and tips it down by `tilt` radians.
    func turn(clockwise angle: Double, down tilt: Float) {
        guard let from = last else { return }
        let eye = from.cameraToDevice.transformPoint(.zero)
        let steps = max(Int(abs(angle) / 0.05), 1)
        for step in 1...steps {
            let part = Float(-angle * Double(step) / Double(steps))
            emit(PoseFrame(time: 0, cameraToDevice: .translation(eye) * .rotationY(part) * .translation(-eye) * from.cameraToDevice
                               * .rotationX(-tilt * Float(step) / Float(steps)),
                           tracking: from.tracking))
        }
    }

    func start() {
        if let problem {
            onProblem?(problem)
            return
        }
        guard paced, timer == nil else { return }
        timer = Task { @MainActor in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(1000 / 60))
                if let last {
                    emit(last)
                }
            }
        }
    }

    func stop() {
        timer?.cancel()
        timer = nil
    }

    /// The moment the feed was made, which is when the app launched.
    private let launched = ContinuousClock.now

    /// Waits until `seconds` after launch, in real time, so that a message shown then is still up when the pictures
    /// are taken. A feed that is not paced does not wait: its time only moves when the gallery sends a pose.
    func hold(untilLaunchPlus seconds: Double) async {
        guard paced else { return }
        try? await Task.sleep(until: launched.advanced(by: .seconds(seconds)), clock: .continuous)
    }

    /// Sends `pose` at the next frame, or `seconds` later than that. Only its place and tracking are kept.
    func emit(_ pose: PoseFrame, waited seconds: Double = 0) {
        let time = (last?.time ?? -GalleryFeed.frameInterval) + GalleryFeed.frameInterval + seconds
        let sent = PoseFrame(time: time, cameraToDevice: pose.cameraToDevice, tracking: pose.tracking)
        last = sent
        onFrame?(sent)
    }

    func projection(viewportSize: CGSize, near: Float, far: Float) -> Mat4? {
        guard viewportSize.width > 0, viewportSize.height > 0 else { return nil }
        return Mat4.perspective(verticalFieldOfView: GalleryFeed.verticalFieldOfView,
                                aspect: Float(viewportSize.width / viewportSize.height), near: near, far: far)
    }

    func backdrop(viewportSize: CGSize) -> StageContent.Backdrop? {
        .plain
    }

    /// Nothing to forget: the gallery's world is the same every time.
    func startNewWorld() {}
}

/// Camera poses for the walks the gallery plays: at eye height, tipped down as the scripted walk is,
/// facing along each walk, at 60 a second.
private enum GalleryPoses {
    /// The camera's height above the floor, in metres: a phone held in front of the player.
    static let eyeHeight: Float = 1.4
    /// The walking speed, in metres a second.
    static let speed = 1.0

    /// The camera at `plan`, facing `heading` (radians, 0 is plan east). The default faces north.
    static func pose(at plan: Vec2, heading: Double = .pi / 2, tracking: TrackingQuality = .normal) -> PoseFrame {
        let camera = Mat4.translation(SIMD3(Float(plan.x), eyeHeight, Float(-plan.y)))
            * Mat4.rotationY(Float(heading - .pi / 2)) * Mat4.rotationX(Float(-ScriptedWalk.tiltDown))
        return PoseFrame(time: 0, cameraToDevice: camera, tracking: tracking)
    }

    /// Poses along a straight walk from `start` to `end` at `speed`, the first at `start`.
    static func walk(from start: Vec2, to end: Vec2) -> [PoseFrame] {
        let count = max(Int(((end - start).length / speed * ScriptedPlayer.frameRate).rounded()), 1)
        let heading = atan2(end.y - start.y, end.x - start.x)
        return (0...count).map { index in
            let fraction = Double(index) / Double(count)
            return pose(at: start + (end - start) * fraction, heading: heading)
        }
    }

    /// The same pose moved `metres` east, as a jump in the camera's position.
    static func shifted(_ pose: PoseFrame, east metres: Float) -> PoseFrame {
        PoseFrame(time: pose.time, cameraToDevice: Mat4.translation(SIMD3(metres, 0, 0)) * pose.cameraToDevice,
                  tracking: pose.tracking)
    }
}
#endif
#endif

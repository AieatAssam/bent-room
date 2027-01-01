#if DEBUG
#if canImport(Metal) && canImport(CoreVideo) && canImport(CoreGraphics) && canImport(AVFoundation)
import BentAR
import BentLevels
import BentWorld
import CoreGraphics
import Foundation

/// Every screen of the app, each reached through the app's own routes, so that the layout can be photographed
/// on any simulator (`Tools/screens.sh`). Launch with `-screen <case>`. Debug builds only.
public enum ScreenGallery: String, CaseIterable {
    case firstRun, levels, levelsFinished, cameraDenied, cameraUnsupported
    case setupCorner, setupWalk, setupConfirm, setupTooSmall, setupTrackingLost
    case playStart, playPassing, playNotice, playKey, playHint, playMessage, playLeave, playRecheck, playRelocalising
    case endLoop, endBent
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
    /// The frames of still camera that make the passing line show: its first line waits four seconds of pose time.
    private static let stillFrames = 360
    /// How long the gallery waits for the app to start or the rooms to bake, in steps of `waitStep`.
    private static let waitStep: Duration = .milliseconds(10)
    private static let maxWaitSteps = 1000
    /// The side of the clear space each level is set up on: the scripted walk's own space, and Bent's 3 m.
    private static let clearSide = 2.4
    private static let bentClearSide = 3.0

    /// The app for this case. Once `start()` has run, the gallery reaches the case's state in the background.
    @MainActor public func makeApp() -> AppModel {
        let app = buildApp(paced: true)
        Task { @MainActor in
            await self.reach(app)
        }
        return app
    }

    /// The app for this case on a cleared suite. An unpaced feed sends poses only when `reach` does.
    @MainActor func buildApp(paced: Bool) -> AppModel {
        let defaults = UserDefaults(suiteName: ScreenGallery.defaultsSuite)!
        defaults.removePersistentDomain(forName: ScreenGallery.defaultsSuite)
        let progress = ProgressStore(defaults: defaults)
        if self != .firstRun {
            progress.markFirstRunSeen()
        }
        if self == .levelsFinished {
            for level in [LevelKind.loop, .flip, .bent] {
                progress.complete(level)
            }
        }
        let feed = GalleryFeed(problem: problem, paced: paced)
        return AppModel(feed: feed, progress: progress)
    }

    /// The camera problem this case shows, if it shows one.
    private var problem: CameraProblem? {
        switch self {
        case .cameraDenied: .denied
        case .cameraUnsupported: .unsupported
        default: nil
        }
    }

    /// Drives the app from its first screen to this case's state. Returns once the steps are done, or
    /// when the app does not start or the rooms do not bake.
    @MainActor func reach(_ app: AppModel) async {
        guard let feed = app.feed as? GalleryFeed,
              await ScreenGallery.waitUntil({ app.route != nil }) else { return }
        switch self {
        case .firstRun, .levels, .levelsFinished:
            break
        case .cameraDenied, .cameraUnsupported:
            app.chooseLevel(.loop, mode: .story)
        case .setupCorner:
            app.chooseLevel(.loop, mode: .story)
            feed.emit(GalleryPoses.pose(at: .zero))
        case .setupWalk:
            app.chooseLevel(.loop, mode: .story)
            guard let setup = ScreenGallery.setup(app) else { return }
            _ = ScreenGallery.measure(setup, feed: feed, corners: ScreenGallery.twoSides(ScreenGallery.clearSide), finish: false)
        case .setupConfirm:
            app.chooseLevel(.loop, mode: .story)
            guard let setup = ScreenGallery.setup(app) else { return }
            let end = ScreenGallery.measure(setup, feed: feed, corners: ScreenGallery.square(ScreenGallery.clearSide), finish: true)
            // Then to the middle of the south edge, looking north over the grid, as the question asks.
            let south = Vec2(ScreenGallery.clearSide / 2, 0)
            for pose in GalleryPoses.walk(from: end.planPosition, to: south) {
                feed.emit(pose)
            }
            feed.emit(GalleryPoses.pose(at: south))
        case .setupTooSmall:
            app.chooseLevel(.bent, mode: .story)
            guard let setup = ScreenGallery.setup(app) else { return }
            _ = ScreenGallery.measure(setup, feed: feed, corners: ScreenGallery.square(ScreenGallery.clearSide), finish: true)
        case .setupTrackingLost:
            app.chooseLevel(.loop, mode: .story)
            feed.emit(GalleryPoses.pose(at: .zero))
            feed.emit(GalleryPoses.pose(at: .zero, tracking: .lost(.limited)))
        case .playStart:
            guard let walk = await ScreenGallery.openLevel(.loop, app: app, feed: feed),
                  let play = ScreenGallery.play(app) else { return }
            ScreenGallery.feedScripted(walk, play: play, feed: feed, upTo: ScreenGallery.settledFrames)
        case .playPassing:
            guard let walk = await ScreenGallery.openLevel(.loop, app: app, feed: feed),
                  let play = ScreenGallery.play(app) else { return }
            // The walk goes on until the passing line shows, then the camera stays there.
            let stopped = ScreenGallery.feedScripted(walk, play: play, feed: feed, until: { play.passingLine != nil })
            for _ in 0..<ScreenGallery.stillFrames {
                feed.emit(stopped)
            }
        case .playNotice:
            guard let walk = await ScreenGallery.openLevel(.loop, app: app, feed: feed) else { return }
            // Walks west, out of the play area, and stays there.
            let start = walk.poses[0].planPosition
            for pose in GalleryPoses.walk(from: start, to: Vec2(-0.6, start.y)) {
                feed.emit(pose)
            }
        case .playKey:
            guard let walk = await ScreenGallery.openLevel(.flip, app: app, feed: feed),
                  let play = ScreenGallery.play(app) else { return }
            ScreenGallery.feedScripted(walk, play: play, feed: feed, until: { play.holdsKey })
        case .playHint:
            guard let walk = await ScreenGallery.openLevel(.bent, app: app, feed: feed),
                  let play = ScreenGallery.play(app) else { return }
            play.tap(.toggleHint)
            ScreenGallery.feedScripted(walk, play: play, feed: feed, upTo: ScreenGallery.settledFrames)
        case .playMessage:
            guard let walk = await ScreenGallery.openLevel(.bent, app: app, feed: feed),
                  let play = ScreenGallery.play(app) else { return }
            ScreenGallery.feedScripted(walk, play: play, feed: feed, until: { play.hud?.message != nil })
        case .playLeave:
            guard let walk = await ScreenGallery.openLevel(.flip, app: app, feed: feed),
                  let play = ScreenGallery.play(app) else { return }
            ScreenGallery.feedScripted(walk, play: play, feed: feed, until: { play.holdsKey })
            play.requestLeave { app.showLevels() }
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
            // Eleven seconds of pose time later the camera is still relocalising, so Measure again is offered.
            feed.emit(lost, waited: 11)
        case .endLoop:
            guard let walk = await ScreenGallery.openLevel(.loop, app: app, feed: feed),
                  let play = ScreenGallery.play(app) else { return }
            ScreenGallery.feedScripted(walk, play: play, feed: feed, until: { play.completed })
        case .endBent:
            guard let walk = await ScreenGallery.openLevel(.bent, app: app, feed: feed),
                  let play = ScreenGallery.play(app) else { return }
            ScreenGallery.feedScripted(walk, play: play, feed: feed, until: { play.completed })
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

    /// Chooses `level`, measures a square of its clear side, walks to the scripted start and confirms the grid.
    /// Returns the level's scripted walk once the rooms are baked, or nil when the app does not get there.
    @MainActor private static func openLevel(_ level: LevelKind, app: AppModel, feed: GalleryFeed) async -> ScriptedWalk? {
        let walk = ScriptedWalk(level: level)
        app.chooseLevel(level, mode: .story)
        guard let setup = setup(app) else { return nil }
        let side = level == .bent ? bentClearSide : clearSide
        let end = measure(setup, feed: feed, corners: square(side), finish: true)
        // The scripted walk starts in the room, so the player walks there first, as it would in the room.
        for pose in GalleryPoses.walk(from: end.planPosition, to: walk.poses[0].planPosition) {
            feed.emit(pose)
        }
        setup.perform(.itsClear)
        guard let play = play(app), await waitUntil({ play.isReady }) else { return nil }
        return walk
    }

    /// Walks the corners as the setup walk does: the first pose marks the corner. Returns the last pose.
    @MainActor private static func measure(_ setup: SetupModel, feed: GalleryFeed, corners: [Vec2],
                                           finish: Bool) -> PoseFrame {
        let poses = GalleryPoses.walk(through: corners)
        feed.emit(poses[0])
        setup.perform(.markCorner)
        for pose in poses.dropFirst() {
            feed.emit(pose)
        }
        if finish {
            setup.perform(.finishWalk)
        }
        return poses[poses.count - 1]
    }

    /// Sends the scripted walk's poses from its first, with its taps, until `upTo` poses or until `done` says stop.
    /// Returns the last pose sent.
    @MainActor @discardableResult
    private static func feedScripted(_ walk: ScriptedWalk, play: PlayModel, feed: GalleryFeed,
                                     upTo count: Int = .max, until done: () -> Bool = { false }) -> PoseFrame {
        var last = walk.poses[0]
        for index in walk.poses.indices where index < count {
            for action in walk.actions(at: index) {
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

    @MainActor private static func setup(_ app: AppModel) -> SetupModel? {
        guard case .setup(let setup)? = app.route else { return nil }
        return setup
    }

    @MainActor private static func play(_ app: AppModel) -> PlayModel? {
        guard case .play(let play)? = app.route else { return nil }
        return play
    }

    /// The first two sides of a square of `side` metres, with the third corner reached but not finished.
    private static func twoSides(_ side: Double) -> [Vec2] {
        [Vec2(0, 0), Vec2(side, 0), Vec2(side, side)]
    }

    /// The corners of a square of `side` metres, as a setup walk goes round it.
    private static func square(_ side: Double) -> [Vec2] {
        [Vec2(0, 0), Vec2(side, 0), Vec2(side, side), Vec2(0, side)]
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
    /// One floor of 4 square metres, so that the grid can be confirmed.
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

    /// Poses along straight legs through `points`, each leg starting where the last one ended.
    static func walk(through points: [Vec2]) -> [PoseFrame] {
        var poses: [PoseFrame] = []
        for (start, end) in zip(points, points.dropFirst()) {
            let leg = walk(from: start, to: end)
            poses += poses.isEmpty ? leg : Array(leg.dropFirst())
        }
        return poses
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

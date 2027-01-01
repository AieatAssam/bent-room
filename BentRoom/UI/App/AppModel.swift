#if canImport(Metal) && canImport(CoreVideo) && canImport(CoreGraphics) && canImport(AVFoundation)
import BentAR
import BentAudio
import BentLevels
import BentRender
import BentWorld
import Metal
import Observation
#if os(iOS)
import UIKit
#endif

/// The app's screens and the camera they share. It owns the camera feed, the stage and the progress,
/// and it is the only thing that hooks the feed's poses: each pose goes to whichever screen is current,
/// so a screen that closes can never unhook a newer one.
@MainActor
@Observable
public final class AppModel {
    public enum Route {
        case firstRun
        case levels
        case setup(SetupModel)
        case play(PlayModel)
        case mirrorHands(MirrorHandsModel)
        /// The camera cannot give poses, or the stage stopped drawing. The screen says so, with a way back.
        case cameraProblem(CameraProblem)
    }

    /// The screen now shown.
    public private(set) var route: Route? {
        didSet { updateIdleTimer() }
    }
    /// The stage that draws the rooms. Created the first time a level needs it.
    public private(set) var stage: StageRenderer?

    public let progress: ProgressStore
    @ObservationIgnored public let feed: CameraFeed
    @ObservationIgnored private let sound: SoundPlayer
    /// The scripted walk the app plays instead of the player, or nil for a real game.
    @ObservationIgnored private let script: ScriptedWalk?
    @ObservationIgnored private var buildTask: Task<Void, Never>?

    /// The app with a camera feed. `script` is set only for `-scriptedWalk`, where `feed` replays its walk.
    public init(feed: CameraFeed, progress: ProgressStore, script: ScriptedWalk? = nil,
                sound: SoundPlayer = SoundPlayer()) {
        self.feed = feed
        self.progress = progress
        self.script = script
        self.sound = sound
        feed.onFrame = { [weak self] pose in
            self?.forward(pose)
        }
        feed.onProblem = { [weak self] problem in
            self?.showProblem(problem)
        }
    }

    /// The app that plays `level` from `-scriptedWalk`: the walk's own feed, with no progress saved.
    public static func scripted(level: LevelKind, progress: ProgressStore) -> AppModel {
        let walk = ScriptedWalk(level: level)
        return AppModel(feed: ScriptedFeed(frames: walk.poses), progress: progress, script: walk)
    }

    /// Opens the first screen: the safety note once, then the level list. A scripted walk opens its level.
    public func start() {
        sound.start()
        if let script {
            openPlay(PlayModel(level: script.level, space: script.space, mode: .story, feed: feed,
                               script: script, playSound: playSound, onComplete: { _ in }))
        } else {
            route = progress.firstRunSeen ? .levels : .firstRun
        }
    }

    /// The player has read the safety note.
    public func dismissFirstRun() {
        progress.markFirstRunSeen()
        route = .levels
    }

    /// Starts setup for `level`. The level then plays on the space the player measures.
    public func chooseLevel(_ level: LevelKind, mode: GameSession.Mode) {
        buildTask?.cancel()
        route = .setup(SetupModel(level: level, feed: feed) { [weak self] ready, space, trust in
            self?.beginPlay(ready, space: space, mode: mode, carrying: trust)
        })
        startCamera()
    }

    /// Plays the level after `finished` at once, on the same space and the same world, when that space fits
    /// it. Otherwise setup measures again for it.
    public func playNext(after finished: PlayModel) {
        guard let next = AppModel.nextLevel(after: finished.level) else { return }
        guard AppModel.fits(finished.space, next) else {
            chooseLevel(next, mode: .story)
            return
        }
        // The next level starts from the same tracking detector, so a jump since the last sample is caught.
        let model = PlayModel(level: next, space: finished.space, mode: .story, carrying: finished.trust,
                              feed: feed, playSound: playSound) { [weak self] done in
            self?.finish(done, mode: .story)
        }
        model.onMeasureAgain = { [weak self] in
            self?.chooseLevel(next, mode: .story)
        }
        // The screen reports a touch only when it starts or ends, so a finger held through "Next level" is carried over.
        model.setPeeking(finished.peeking)
        openPlay(model)
    }

    public func openMirrorHands() {
        let model = MirrorHandsModel(feed: feed)
        route = .mirrorHands(model)
        startCamera()
    }

    /// Back to the level list. The camera stops, and so does any rooms still baking.
    public func showLevels() {
        buildTask?.cancel()
        feed.stop()
        route = .levels
    }

    /// The next level in story order, after the one just finished, if there is one.
    public static func nextLevel(after level: LevelKind) -> LevelKind? {
        LevelKind(rawValue: level.rawValue + 1)
    }

    /// The stage stopped drawing. Routed to the same plain screen as a camera failure.
    public func stageFailed(_ message: String) {
        logCameraFailure(message)
        showProblem(.failed(message))
    }

    /// The setup has confirmed the space. The camera is already running on the same world, so it is not reset.
    /// The setup's tracking detector goes on with the level, so a jump since the confirmation is caught.
    private func beginPlay(_ level: LevelKind, space: PlaySpace, mode: GameSession.Mode, carrying trust: PositionTrust) {
        let model = PlayModel(level: level, space: space, mode: mode, carrying: trust, feed: feed,
                              playSound: playSound) { [weak self] finished in
            self?.finish(finished, mode: mode)
        }
        model.onMeasureAgain = { [weak self] in
            self?.chooseLevel(level, mode: mode)
        }
        openPlay(model)
    }

    /// Whether a space measured for one level has the grid and cell size of `level`, so it can be played as it is.
    private static func fits(_ space: PlaySpace, _ level: LevelKind) -> Bool {
        space.area.grid.columns == level.gridSide && space.area.grid.rows == level.gridSide
            && level.cellRange.contains(space.area.cellSize)
    }

    /// Records a finished level. Wandering and scripted walks finish nothing that is kept.
    private func finish(_ level: LevelKind, mode: GameSession.Mode) {
        guard script == nil, mode == .story else { return }
        progress.complete(level)
    }

    /// Starts a new world for a setup or Mirror Hands, then the camera. Never called during a game, so the
    /// origin never moves under the player.
    private func startCamera() {
        do {
            _ = try stageRenderer()
        } catch {
            logCameraFailure(error.localizedDescription)
            showProblem(.failed(error.localizedDescription))
            return
        }
        feed.startNewWorld()
        // A camera that cannot run has already said so, and its screen is shown.
        if case .cameraProblem = route { return }
        feed.start()
    }

    /// Shows a level's rooms: the player sees the real room while the rooms bake, and the level starts
    /// when they are ready. Scripted walks start their feed here, once the rooms are ready.
    private func openPlay(_ model: PlayModel) {
        route = .play(model)
        buildTask?.cancel()
        buildTask = Task { [weak self] in
            let notice = Task { @MainActor in
                do {
                    try await Task.sleep(for: PlayModel.buildingNoticeDelay)
                } catch {
                    return
                }
                model.showBuilding()
            }
            defer { notice.cancel() }
            do {
                guard let stage = try self?.stageRenderer() else { return }
                try await stage.prepare(layout: model.layout, meshes: model.meshKeys)
                try Task.checkCancellation()
                guard let self, case .play(let current)? = self.route, current === model else { return }
                model.markReady()
                if self.script != nil {
                    self.feed.start()
                }
            } catch is CancellationError {
                return
            } catch {
                logCameraFailure(error.localizedDescription)
                self?.showProblem(.failed(error.localizedDescription))
            }
        }
    }

    private func stageRenderer() throws -> StageRenderer {
        if let stage { return stage }
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw MetalRendererError.resourceCreationFailed("Metal device")
        }
        let made = try StageRenderer(device: device)
        stage = made
        return made
    }

    private func playSound(_ cue: SoundCue) {
        sound.play(cue)
    }

    /// Gives each pose to the current screen. A pose for a screen that is not shown goes nowhere.
    private func forward(_ pose: PoseFrame) {
        switch route {
        case .setup(let model)?:
            model.receive(pose)
        case .play(let model)?:
            model.receive(pose)
        case .mirrorHands(let model)?:
            model.receive(pose)
        case .firstRun?, .levels?, .cameraProblem?, nil:
            break
        }
    }

    private func showProblem(_ problem: CameraProblem) {
        buildTask?.cancel()
        feed.stop()
        route = .cameraProblem(problem)
    }

    /// Whether the screen shows the live camera: setup, play and Mirror Hands.
    public var isOnCameraScreen: Bool {
        switch route {
        case .setup?, .play?, .mirrorHands?: true
        case .firstRun?, .levels?, .cameraProblem?, nil: false
        }
    }

    /// The phone must not lock while the player walks: the idle timer is off on camera screens only.
    private func updateIdleTimer() {
        #if os(iOS)
        UIApplication.shared.isIdleTimerDisabled = isOnCameraScreen
        #endif
    }
}
#endif

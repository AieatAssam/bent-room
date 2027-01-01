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
        /// "How to play": four picture cards, after the first run's safety note or from the level list.
        case tour(TourModel)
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
    /// The task that bakes the level being shown, so that leaving it can cancel the bake.
    @ObservationIgnored private(set) var buildTask: Task<Void, Never>?
    /// Bakes a level's meshes into the stage. The app uses the stage's own bake; a test holds it open.
    @ObservationIgnored private let bake: @MainActor (StageRenderer, RoomLayout, [MeshKey]) async throws -> Void
    /// Says a line to VoiceOver. A test listens here instead.
    @ObservationIgnored private let say: (PlayAnnouncer.Speech) -> Void
    /// The square placed in the current AR world. It is dropped only with that world (see `resetWorld`), so a
    /// level started while it is kept opens on it without a new world, when it fits.
    @ObservationIgnored private var kept: KeptSpace?

    /// The app with a camera feed. `script` is set only for `-scriptedWalk`, where `feed` replays its walk.
    public init(feed: CameraFeed, progress: ProgressStore, script: ScriptedWalk? = nil,
                sound: SoundPlayer = SoundPlayer(),
                bake: @escaping @MainActor (StageRenderer, RoomLayout, [MeshKey]) async throws -> Void = { stage, layout, meshes in
                    try await stage.prepare(layout: layout, meshes: meshes)
                },
                say: ((PlayAnnouncer.Speech) -> Void)? = nil) {
        self.feed = feed
        self.progress = progress
        self.script = script
        self.sound = sound
        self.bake = bake
        self.say = say ?? announce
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

    /// Opens the first screen: the safety note once, then the level list. A scripted walk opens its level, and
    /// starts no sound, since the recordings have none.
    public func start() {
        if let script {
            openPlay(PlayModel(level: script.level, space: script.space, mode: .story, feed: feed,
                               script: script, playSound: playSound, onComplete: { _ in }))
        } else {
            sound.start()
            route = progress.firstRunSeen ? .levels : .firstRun
        }
    }

    /// The player has read the safety note. The tour comes next, then the level list.
    public func dismissFirstRun() {
        progress.markFirstRunSeen()
        route = .tour(makeTour())
    }

    /// Shows the tour again from the level list. It goes back to the list when done.
    public func openTour() {
        route = .tour(makeTour())
    }

    /// A tour that ends, by its last card or by Skip, at the level list.
    private func makeTour() -> TourModel {
        TourModel { [weak self] in
            self?.route = .levels
        }
    }

    /// Starts setup for `level`. With a kept space, the world is not reset, and setup opens on
    /// its square if the level fits in it. Otherwise a new world is started and the player places the square.
    public func chooseLevel(_ level: LevelKind, mode: GameSession.Mode) {
        openSetup(level, mode: mode, newWorld: kept == nil)
    }

    /// Plays the level after `finished` at once, on the same space and the same world, when that space fits
    /// it. Otherwise setup opens for it.
    public func playNext(after finished: PlayModel) {
        guard let next = AppModel.nextLevel(after: finished.level) else { return }
        playKeepingSpace(next, mode: .story, after: finished)
    }

    /// Free wandering in Bent, from its end card, on the space Bent was played on.
    public func wander(after finished: PlayModel) {
        playKeepingSpace(.bent, mode: .wander, after: finished)
    }

    /// Plays a finished level once more from its end card, with the way hidden. The switch on the list stays as it is.
    public func playAgainWithoutGuide(after finished: PlayModel) {
        play(finished.level, space: finished.space, mode: .story, guided: false, carrying: finished.trust,
             peeking: finished.peeking)
    }

    /// Plays `level` on the space of `finished`, as `playNext` does, or sends the player to setup when it does not fit.
    private func playKeepingSpace(_ level: LevelKind, mode: GameSession.Mode, after finished: PlayModel) {
        guard AppModel.fits(finished.space, level) else {
            chooseLevel(level, mode: mode)
            return
        }
        // The screen reports a touch only when it starts or ends, so a finger held through the button is carried over.
        play(level, space: finished.space, mode: mode, carrying: finished.trust, peeking: finished.peeking)
    }

    public func openMirrorHands() {
        let model = MirrorHandsModel(feed: feed) { [weak self] in
            self?.resetWorld()
        }
        model.onSpeech = say
        route = .mirrorHands(model)
        startCamera(newWorld: true)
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

    /// Starts setup for `level`. `newWorld` says whether the AR world is reset first, which also drops the kept space.
    private func openSetup(_ level: LevelKind, mode: GameSession.Mode, newWorld: Bool) {
        buildTask?.cancel()
        let starting = newWorld ? nil : kept
        let setup = SetupModel(level: level, kept: starting, feed: feed,
                               startNewWorld: { [weak self] in self?.resetWorld() },
                               dropSpace: { [weak self] in self?.kept = nil }) { [weak self] confirmation in
            self?.beginPlay(level, confirmation, mode: mode)
        }
        setup.onSpeech = say
        route = .setup(setup)
        startCamera(newWorld: newWorld)
    }

    /// The setup has confirmed the square. The camera is already running on the same world, so it is not reset.
    /// The setup's tracking detector goes on with the level, so a jump since the confirmation is caught.
    private func beginPlay(_ level: LevelKind, _ confirmation: SetupGuide.Confirmation, mode: GameSession.Mode) {
        kept = confirmation.kept
        play(level, space: confirmation.space, mode: mode, carrying: confirmation.trust, peeking: false)
    }

    /// Opens a level on `space`, with the tracking detector from the screen before it. Every way into a level
    /// goes through here. `guided` is the switch on the level list unless given. "Place again" on it goes back to setup, with a new world.
    private func play(_ level: LevelKind, space: PlaySpace, mode: GameSession.Mode, guided: Bool? = nil,
                      carrying trust: PositionTrust, peeking: Bool) {
        let model = PlayModel(level: level, space: space, mode: mode,
                              guided: mode == .story && (guided ?? progress.guideOn), carrying: trust,
                              hasPeeked: progress.hasPeeked, feed: feed,
                              playSound: playSound) { [weak self] finished in
            self?.finish(finished, mode: mode)
        }
        model.onPlaceAgain = { [weak self] in
            self?.placeAgain(level, mode: mode)
        }
        model.setPeeking(peeking)
        openPlay(model)
    }

    /// Setup for `level` on a new world, whatever space was kept: the player places the square again.
    private func placeAgain(_ level: LevelKind, mode: GameSession.Mode) {
        openSetup(level, mode: mode, newWorld: true)
    }

    /// Whether a space set up for one level has the grid and cell size of `level`, so it can be played as it is.
    private static func fits(_ space: PlaySpace, _ level: LevelKind) -> Bool {
        space.area.grid.columns == level.gridSide && space.area.grid.rows == level.gridSide
            && level.cellRange.contains(space.area.cellSize)
    }

    /// Records a finished level. Wandering and scripted walks finish nothing that is kept.
    private func finish(_ level: LevelKind, mode: GameSession.Mode) {
        guard script == nil, mode == .story else { return }
        progress.complete(level)
    }

    /// Starts the camera for a setup or Mirror Hands, on a new world when `newWorld`. A kept world is resumed
    /// as it was. Never called during a game, so the origin never moves under the player.
    private func startCamera(newWorld: Bool) {
        do {
            _ = try stageRenderer()
        } catch {
            logCameraFailure(error.localizedDescription)
            showProblem(.failed(error.localizedDescription))
            return
        }
        if newWorld {
            resetWorld()
        }
        // A camera that cannot run has already said so, and its screen is shown.
        if case .cameraProblem = route { return }
        feed.start()
    }

    /// Starts a new AR world and drops the kept space, which was placed in the old one. The only place a
    /// world is started, so the space can never outlive its world.
    private func resetWorld() {
        kept = nil
        feed.startNewWorld()
    }

    /// Shows a level's rooms: the player sees the real room while the rooms bake, and the level starts
    /// when they are ready. Scripted walks start their feed here, once the rooms are ready.
    private func openPlay(_ model: PlayModel) {
        model.onSpeech = say
        route = .play(model)
        buildTask?.cancel()
        let bake = self.bake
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
                try await bake(stage, model.layout, model.meshKeys)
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
        case .firstRun?, .tour?, .levels?, .cameraProblem?, nil:
            break
        }
    }

    private func showProblem(_ problem: CameraProblem) {
        buildTask?.cancel()
        kept = nil
        feed.stop()
        route = .cameraProblem(problem)
    }

    /// Whether the screen shows the live camera: setup, play and Mirror Hands.
    public var isOnCameraScreen: Bool {
        switch route {
        case .setup?, .play?, .mirrorHands?: true
        case .firstRun?, .tour?, .levels?, .cameraProblem?, nil: false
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

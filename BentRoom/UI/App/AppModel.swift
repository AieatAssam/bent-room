#if canImport(Metal) && canImport(CoreVideo) && canImport(CoreGraphics) && canImport(AVFoundation)
import BentAR
import BentAudio
import BentLevels
import BentRender
import BentWorld
import Metal
import Observation

/// The app's screens and the camera they share. It owns the camera feed and the stage, and it is the
/// only thing that hooks the feed's poses: each pose goes to whichever screen is current, so a screen
/// that closes can never unhook a newer one.
@MainActor
@Observable
public final class AppModel {
    public enum Route {
        case play(PlayModel)
        /// The camera cannot give poses, or the stage stopped drawing. The screen says so, with a way back.
        case cameraProblem(CameraProblem)
    }

    /// The screen now shown. Nil before the first screen opens.
    public private(set) var route: Route?
    /// The stage that draws the rooms. Created the first time a level needs it.
    public private(set) var stage: StageRenderer?

    @ObservationIgnored public let feed: CameraFeed
    @ObservationIgnored public let sound: SoundPlayer
    /// The scripted walk the app plays instead of the player, or nil for a real game.
    @ObservationIgnored private let script: ScriptedWalk?
    @ObservationIgnored private var buildTask: Task<Void, Never>?

    /// The app with a camera feed. Pass a scripted walk and its feed to play without a phone.
    public init(feed: CameraFeed, script: ScriptedWalk? = nil, sound: SoundPlayer = SoundPlayer()) {
        self.feed = feed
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
    public static func scripted(level: LevelKind) -> AppModel {
        let walk = ScriptedWalk(level: level)
        return AppModel(feed: ScriptedFeed(frames: walk.poses), script: walk)
    }

    /// Opens the scripted level, or nothing for a real launch until the screens are wired.
    public func start() {
        sound.start()
        guard let script else { return }
        openPlay(PlayModel(level: script.level, space: script.space, mode: .story, feed: feed,
                           script: script, playSound: { [sound] cue in sound.play(cue) },
                           onComplete: { _ in }))
    }

    /// Shows a level's rooms: the camera starts at once so the player sees the real room while the
    /// rooms bake, and the level starts when the bake is done.
    private func openPlay(_ model: PlayModel) {
        route = .play(model)
        // A scripted walk starts with its first pose, so it starts only once the rooms are ready.
        if script == nil {
            feed.start()
        }
        buildTask?.cancel()
        buildTask = Task { [weak self] in
            let notice = Task { @MainActor in
                do {
                    try await Task.sleep(for: PlayModel.buildingNoticeDelay)
                } catch {
                    return
                }
                model.setBuilding(true)
            }
            defer { notice.cancel() }
            do {
                let stage = try self?.stageRenderer()
                guard let stage else { return }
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

    /// Gives each pose to the current screen. Poses for a screen that is not shown go nowhere.
    private func forward(_ pose: PoseFrame) {
        switch route {
        case .play(let model)?:
            model.receive(pose)
        case .cameraProblem, nil:
            break
        }
    }

    private func showProblem(_ problem: CameraProblem) {
        feed.stop()
        route = .cameraProblem(problem)
    }
}
#endif

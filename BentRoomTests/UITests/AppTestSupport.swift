import BentAR
import BentLevels
import BentRender
import BentUI
import BentWorld
import Foundation
import XCTest

#if canImport(CoreVideo) && canImport(CoreGraphics)
/// A camera that the test drives by hand: it emits poses, and it can lose its picture or report a problem.
@MainActor
final class FakeCameraFeed: CameraFeed {
    var onFrame: ((PoseFrame) -> Void)?
    var onProblem: ((CameraProblem) -> Void)?
    var horizontalPlanes: [HorizontalPlane] = []
    /// Whether the camera has a picture. Without one, the stage has no backdrop to show.
    var hasPicture = true
    private(set) var isRunning = false
    private(set) var worldsStarted = 0

    func start() {
        isRunning = true
    }

    func stop() {
        isRunning = false
    }

    func startNewWorld() {
        worldsStarted += 1
    }

    func projection(viewportSize: CGSize, near: Float, far: Float) -> Mat4? {
        guard viewportSize.width > 0, viewportSize.height > 0 else { return nil }
        return Mat4.perspective(verticalFieldOfView: Float.pi / 3,
                                aspect: Float(viewportSize.width / viewportSize.height), near: near, far: far)
    }

    func backdrop(viewportSize: CGSize) -> StageContent.Backdrop? {
        hasPicture ? .plain : nil
    }

    /// Hands one pose to whoever is listening, as the real camera would.
    func emit(_ pose: PoseFrame) {
        onFrame?(pose)
    }
}
#endif

/// A fresh defaults database, so tests never touch the app's own values.
func makeDefaults() -> UserDefaults {
    let name = "AppTests-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defaults.removePersistentDomain(forName: name)
    return defaults
}

/// A progress store on fresh defaults, with the first-run note already seen unless told otherwise.
@MainActor
func makeProgress(defaults: UserDefaults = makeDefaults(), firstRunSeen: Bool = true) -> ProgressStore {
    let store = ProgressStore(defaults: defaults)
    if firstRunSeen {
        store.markFirstRunSeen()
    }
    return store
}

/// Waits until `condition` holds, for the rooms' bake, which runs off the main actor.
@MainActor
func waitUntil(file: StaticString = #filePath, line: UInt = #line, _ condition: () -> Bool) async throws {
    for _ in 0..<1000 where !condition() {
        try await Task.sleep(for: .milliseconds(10))
    }
    XCTAssertTrue(condition(), "the condition was not met in time", file: file, line: line)
}

#if canImport(CoreVideo) && canImport(CoreGraphics)
/// Places a square of `side` metres with its near left corner at the origin and its edges along the plan axes, so
/// that the play area's coordinates are the scripted walks' own. `send` hands the pose to the setup, directly or
/// through the app's camera. Returns the pose it was placed from.
@MainActor @discardableResult
func placeSquare(_ setup: SetupModel, side: Double, time: Double = 0, send: (PoseFrame) -> Void,
                 file: StaticString = #filePath, line: UInt = #line) -> PoseFrame {
    let pose = cameraPose(Vec2(side / 2, 0), time: time)
    send(pose)
    let wanted = Words.metres(side)
    // The square starts at the level's starting size, so it is shrunk to the smallest and then grown to the wanted one.
    while setup.screen.size?.canShrink == true {
        setup.perform(.smaller)
    }
    while setup.screen.size?.side != wanted, setup.screen.size?.canGrow == true {
        setup.perform(.larger)
    }
    XCTAssertEqual(setup.screen.size?.side, wanted, "the level has this size", file: file, line: line)
    setup.perform(.place)
    return pose
}
#endif

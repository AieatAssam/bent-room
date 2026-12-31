import BentAR
import BentLevels
import BentRender
import BentUI
import BentWorld
import CoreGraphics
import XCTest

/// A wall clock the test moves by hand.
@MainActor
private final class TestClock {
    var now = 0.0
}

@MainActor
final class PlayModelTests: XCTestCase {
    private let viewport = CGSize(width: 390, height: 844)

    func testTheRoomsGoWhenNoPoseHasArrivedForAQuarterSecond() {
        let walk = ScriptedWalk(level: .loop)
        let clock = TestClock()
        let play = PlayModel(level: .loop, space: walk.space, mode: .story, feed: FakeCameraFeed(), script: walk,
                             playSound: { _ in }, onComplete: { _ in }, clock: { clock.now })
        play.markReady()
        var last = walk.poses[0]
        for pose in walk.poses {
            clock.now = pose.time
            play.receive(pose)
            last = pose
        }
        XCTAssertGreaterThan(play.content(viewportSize: viewport).sceneOpacity, 0, "the rooms show while poses arrive")
        clock.now = last.time + 0.3
        XCTAssertEqual(play.content(viewportSize: viewport).sceneOpacity, 0,
                       "no pose for 0.3 s of wall time, so the rooms go")
    }

    func testPeekingHidesTheRoomsAndTheRoomsReturnWhenLetGo() {
        let walk = ScriptedWalk(level: .loop)
        let clock = TestClock()
        let play = PlayModel(level: .loop, space: walk.space, mode: .story, feed: FakeCameraFeed(), script: walk,
                             playSound: { _ in }, onComplete: { _ in }, clock: { clock.now })
        play.markReady()
        func receive(_ poses: ArraySlice<PoseFrame>) {
            for pose in poses {
                clock.now = pose.time
                play.receive(pose)
            }
        }
        receive(walk.poses.prefix(120))
        XCTAssertGreaterThan(play.content(viewportSize: viewport).sceneOpacity, 0)
        play.setPeeking(true)
        // The rooms fade out over a quarter second of poses, so hold for longer than that.
        receive(walk.poses[120..<150])
        XCTAssertEqual(play.content(viewportSize: viewport).sceneOpacity, 0, "holding the screen shows the real room")
        play.setPeeking(false)
        receive(walk.poses[150..<180])
        XCTAssertGreaterThan(play.content(viewportSize: viewport).sceneOpacity, 0,
                             "the rooms come back once the screen is let go")
    }
}

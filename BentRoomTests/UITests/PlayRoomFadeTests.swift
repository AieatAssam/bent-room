import BentUI
import XCTest

final class PlayRoomFadeTests: XCTestCase {
    func testAFullFadeTakesTheQuarterSecondOfPoseTime() {
        var fade = RoomFade()
        fade.update(cameraBlend: 0, time: 0, cut: false)
        XCTAssertEqual(fade.update(cameraBlend: 1, time: 0.2, cut: false), 0.2, accuracy: 1e-9)
        XCTAssertEqual(fade.update(cameraBlend: 1, time: 0.25, cut: false), 0, accuracy: 1e-9)
    }

    func testAFadeInIsEasedToo() {
        var fade = RoomFade()
        fade.update(cameraBlend: 1, time: 0, cut: false)
        XCTAssertEqual(fade.update(cameraBlend: 0, time: 0.125, cut: false), 0.5, accuracy: 1e-9)
        XCTAssertEqual(fade.update(cameraBlend: 0, time: 1, cut: false), 1, accuracy: 1e-9)
    }

    func testACutGoesToZeroAtOnce() {
        var fade = RoomFade()
        fade.update(cameraBlend: 0, time: 0, cut: false)
        XCTAssertEqual(fade.update(cameraBlend: 0, time: 0.01, cut: true), 0)
    }

    func testRepeatedTimesAndLargeStepsNeitherStallNorOvershoot() {
        var fade = RoomFade()
        fade.update(cameraBlend: 0, time: 0, cut: false)
        XCTAssertEqual(fade.update(cameraBlend: 1, time: 0, cut: false), 1, "no time has passed")
        XCTAssertEqual(fade.update(cameraBlend: 1, time: 100, cut: false), 0, "a long step lands on the target")
        XCTAssertEqual(fade.update(cameraBlend: 1, time: 99, cut: false), 0, "a time going back moves nothing")
    }

    func testTheFirstUpdateSetsTheTargetAtOnce() {
        var fade = RoomFade()
        XCTAssertEqual(fade.update(cameraBlend: 1, time: 5, cut: false), 0)
    }
}

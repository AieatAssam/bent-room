#if canImport(CoreVideo) && canImport(CoreGraphics)
import BentAR
import BentUI
import BentWorld
import XCTest

final class LineSpeechTests: XCTestCase {
    func testANewLineIsSaidAndAnUnchangedOneIsNot() {
        XCTAssertEqual(LineSpeech.changed(["Stand at a corner", nil], since: []), ["Stand at a corner"])
        XCTAssertEqual(LineSpeech.changed(["Stand at a corner", nil], since: ["Stand at a corner", nil]), [])
    }

    func testAChangedLineIsSaidInItsPlace() {
        XCTAssertEqual(LineSpeech.changed(["Walk to the next corner", "Tracking lost"],
                                          since: ["Walk to the next corner", nil]),
                       ["Tracking lost"])
    }

    func testALineThatLeavesAndReturnsIsSaidAgain() {
        XCTAssertEqual(LineSpeech.changed([nil], since: ["Hold the phone up"]), [])
        XCTAssertEqual(LineSpeech.changed(["Hold the phone up"], since: [nil]), ["Hold the phone up"])
    }
}

@MainActor
final class MirrorHandsSpeechTests: XCTestCase {
    func testTheLineUnderThePictureIsSaidWhenItChanges() async {
        let model = MirrorHandsModel(feed: FakeCameraFeed(), startNewWorld: {})
        var said: [String] = []
        model.onSpeech = { said.append($0.text) }
        model.receive(cameraPose(Vec2(0.6, 0.6), time: 0))
        XCTAssertEqual(said, [Words.mirrorHandsStill])
        model.receive(cameraPose(Vec2(0.6, 0.6), time: 1.0 / 60))
        XCTAssertEqual(said, [Words.mirrorHandsStill], "the same line is not said again")
        model.receive(cameraPose(Vec2(0.6, 0.6), time: 2.0 / 60, tracking: .lost(.limited)))
        XCTAssertEqual(said, [Words.mirrorHandsStill, Words.tracking(.limited)])
    }
}
#endif

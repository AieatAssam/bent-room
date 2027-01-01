#if DEBUG && canImport(CoreVideo) && canImport(CoreGraphics)
import BentAR
import BentWorld
@testable import BentUI
import XCTest

@MainActor
final class ScreenGalleryTests: XCTestCase {
    func testEveryCaseIsNamedByItsArgumentAndNothingElseIs() {
        for screen in ScreenGallery.allCases {
            XCTAssertEqual(ScreenGallery.screen(arguments: ["-screen", screen.rawValue]), screen)
        }
        XCTAssertNil(ScreenGallery.screen(arguments: []))
        XCTAssertNil(ScreenGallery.screen(arguments: ["-screen"]))
        XCTAssertNil(ScreenGallery.screen(arguments: ["-screen", "notAScreen"]))
        XCTAssertNil(ScreenGallery.screen(arguments: ["firstRun"]))
        XCTAssertNil(ScreenGallery.screen(arguments: ["-scriptedWalk", "loop"]))
    }

    /// Each case is reached on an unpaced feed, so the steps run without waiting for real poses.
    func testEveryCaseReachesTheStateItIsNamedFor() async {
        for screen in ScreenGallery.allCases {
            let app = screen.buildApp(paced: false)
            app.start()
            await screen.reach(app)
            assertReached(screen, app)
        }
    }

    private func assertReached(_ screen: ScreenGallery, _ app: AppModel,
                               file: StaticString = #filePath, line: UInt = #line) {
        let name = screen.rawValue
        switch screen {
        case .firstRun:
            guard case .firstRun? = app.route else { return XCTFail("\(name): expected the first-run note", file: file, line: line) }
        case .levels:
            guard case .levels? = app.route else { return XCTFail("\(name): expected the level list", file: file, line: line) }
        case .levelsFinished:
            guard case .levels? = app.route else { return XCTFail("\(name): expected the level list", file: file, line: line) }
            XCTAssertTrue(app.progress.progress.wanderingUnlocked, "\(name): Bent is finished", file: file, line: line)
        case .cameraDenied:
            guard case .cameraProblem(.denied)? = app.route else { return XCTFail("\(name): expected the denied camera", file: file, line: line) }
        case .cameraUnsupported:
            guard case .cameraProblem(.unsupported)? = app.route else { return XCTFail("\(name): expected the unsupported camera", file: file, line: line) }
        case .setupCorner:
            guard case .setup(let setup)? = app.route else { return XCTFail("\(name): expected setup", file: file, line: line) }
            XCTAssertEqual(setup.screen.buttons.first?.action, .markCorner, file: file, line: line)
        case .setupWalk:
            guard case .setup(let setup)? = app.route else { return XCTFail("\(name): expected setup", file: file, line: line) }
            XCTAssertNotNil(setup.screen.detail, "\(name): the walked sides are shown", file: file, line: line)
        case .setupConfirm:
            guard case .setup(let setup)? = app.route else { return XCTFail("\(name): expected setup", file: file, line: line) }
            XCTAssertEqual(setup.screen.instruction, Words.confirmQuestion, file: file, line: line)
        case .setupTooSmall:
            guard case .setup(let setup)? = app.route else { return XCTFail("\(name): expected setup", file: file, line: line) }
            let choices = setup.screen.buttons.compactMap { button -> LevelKind? in
                if case .choose(let level) = button.action { return level }
                return nil
            }
            XCTAssertEqual(choices, [.loop, .flip], "\(name): only the levels that fit are offered", file: file, line: line)
        case .setupTrackingLost:
            guard case .setup(let setup)? = app.route else { return XCTFail("\(name): expected setup", file: file, line: line) }
            XCTAssertEqual(setup.screen.problem, Words.tracking(.limited), file: file, line: line)
        case .playStart:
            guard case .play(let play)? = app.route else { return XCTFail("\(name): expected play", file: file, line: line) }
            XCTAssertTrue(play.roomsShowing, "\(name): the player is placed in a room", file: file, line: line)
            XCTAssertNotNil(play.hud?.objective, "\(name): the objective is shown", file: file, line: line)
        case .playPassing:
            guard case .play(let play)? = app.route else { return XCTFail("\(name): expected play", file: file, line: line) }
            XCTAssertNotNil(play.passingLine, "\(name): a passing line is showing", file: file, line: line)
        case .playNotice:
            guard case .play(let play)? = app.route else { return XCTFail("\(name): expected play", file: file, line: line) }
            XCTAssertNotNil(play.hud?.notice, "\(name): the notice is showing", file: file, line: line)
            XCTAssertNotNil(play.hud?.returnArrow, "\(name): the return arrow is showing", file: file, line: line)
        case .playKey:
            guard case .play(let play)? = app.route else { return XCTFail("\(name): expected play", file: file, line: line) }
            XCTAssertTrue(play.holdsKey, "\(name): the key is in hand", file: file, line: line)
        case .playHint:
            guard case .play(let play)? = app.route else { return XCTFail("\(name): expected play", file: file, line: line) }
            XCTAssertEqual(play.hud?.hint, true, "\(name): the hint is on", file: file, line: line)
        case .playMessage:
            guard case .play(let play)? = app.route else { return XCTFail("\(name): expected play", file: file, line: line) }
            XCTAssertNotNil(play.hud?.message, "\(name): a message is showing", file: file, line: line)
        case .playLeave:
            guard case .play(let play)? = app.route else { return XCTFail("\(name): expected play", file: file, line: line) }
            XCTAssertTrue(play.showsLeaveCard, "\(name): the leave question is showing", file: file, line: line)
        case .playRecheck:
            guard case .play(let play)? = app.route else { return XCTFail("\(name): expected play", file: file, line: line) }
            XCTAssertTrue(play.needsRecheck && play.canConfirmSpace, "\(name): the buttons are enabled", file: file, line: line)
        case .playRelocalising:
            guard case .play(let play)? = app.route else { return XCTFail("\(name): expected play", file: file, line: line) }
            XCTAssertEqual(play.hud?.offersMeasureAgain, true, "\(name): Measure again is offered", file: file, line: line)
        case .endLoop:
            guard case .play(let play)? = app.route else { return XCTFail("\(name): expected play", file: file, line: line) }
            XCTAssertTrue(play.completed && play.level == .loop, "\(name): Loop is complete", file: file, line: line)
        case .endBent:
            guard case .play(let play)? = app.route else { return XCTFail("\(name): expected play", file: file, line: line) }
            XCTAssertTrue(play.completed && play.level == .bent, "\(name): Bent is complete", file: file, line: line)
        case .mirrorHands:
            guard case .mirrorHands(let mirror)? = app.route else { return XCTFail("\(name): expected Mirror Hands", file: file, line: line) }
            XCTAssertTrue(mirror.flipped, "\(name): the picture is flipped", file: file, line: line)
        case .mirrorHandsAgain:
            guard case .mirrorHands(let mirror)? = app.route else { return XCTFail("\(name): expected Mirror Hands", file: file, line: line) }
            XCTAssertTrue(mirror.offersAgain && mirror.mirrorAgainEnabled, "\(name): Mirror again is offered", file: file, line: line)
        }
    }
}
#endif

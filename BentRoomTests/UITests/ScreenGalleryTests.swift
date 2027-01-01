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
        case .tour1, .tour2, .tour3, .tour4:
            guard case .tour(let tour)? = app.route, let card = screen.tourCard else {
                return XCTFail("\(name): expected the tour", file: file, line: line)
            }
            XCTAssertEqual(tour.card, card, "\(name): the tour is on its own card", file: file, line: line)
        case .levels:
            guard case .levels? = app.route else { return XCTFail("\(name): expected the level list", file: file, line: line) }
        case .levelsFinished:
            guard case .levels? = app.route else { return XCTFail("\(name): expected the level list", file: file, line: line) }
            XCTAssertTrue(app.progress.progress.wanderingUnlocked, "\(name): Bent is finished", file: file, line: line)
        case .cameraDenied:
            guard case .cameraProblem(.denied)? = app.route else { return XCTFail("\(name): expected the denied camera", file: file, line: line) }
        case .cameraUnsupported:
            guard case .cameraProblem(.unsupported)? = app.route else { return XCTFail("\(name): expected the unsupported camera", file: file, line: line) }
        case .setupPlace:
            guard case .setup(let setup)? = app.route else { return XCTFail("\(name): expected setup", file: file, line: line) }
            XCTAssertEqual(setup.screen.instruction, Words.aimSquare, file: file, line: line)
        case .setupConfirm:
            guard case .setup(let setup)? = app.route else { return XCTFail("\(name): expected setup", file: file, line: line) }
            XCTAssertEqual(setup.screen.instruction, Words.confirmQuestion, file: file, line: line)
        case .setupTrackingLost:
            guard case .setup(let setup)? = app.route else { return XCTFail("\(name): expected setup", file: file, line: line) }
            XCTAssertEqual(setup.screen.problem, Words.tracking(.tooPlain), file: file, line: line)
        case .setupMoved:
            guard case .setup(let setup)? = app.route else { return XCTFail("\(name): expected setup", file: file, line: line) }
            XCTAssertEqual(setup.screen.problem, Words.trackingJumped, file: file, line: line)
        case .playPlaced:
            guard case .play(let play)? = app.route else { return XCTFail("\(name): expected play", file: file, line: line) }
            XCTAssertEqual(play.level, .loop, "\(name): Loop is starting", file: file, line: line)
        case .playStart:
            guard case .play(let play)? = app.route else { return XCTFail("\(name): expected play", file: file, line: line) }
            XCTAssertTrue(play.roomsShowing, "\(name): the player is placed in a room", file: file, line: line)
            XCTAssertEqual(play.hud?.objective, Words.putDownLantern, "\(name): the lantern is to be put down", file: file, line: line)
        case .playFindLantern:
            guard case .play(let play)? = app.route else { return XCTFail("\(name): expected play", file: file, line: line) }
            XCTAssertEqual(play.hud?.objective, Words.findLantern, "\(name): the lantern is to be found", file: file, line: line)
        case .playPassing:
            guard case .play(let play)? = app.route else { return XCTFail("\(name): expected play", file: file, line: line) }
            XCTAssertNotNil(play.passingLine, "\(name): a passing line is showing", file: file, line: line)
        case .endLoop:
            guard case .play(let play)? = app.route else { return XCTFail("\(name): expected play", file: file, line: line) }
            XCTAssertTrue(play.completed && play.level == .loop, "\(name): Loop is complete", file: file, line: line)
        case .playNotice:
            guard case .play(let play)? = app.route else { return XCTFail("\(name): expected play", file: file, line: line) }
            XCTAssertNotNil(play.hud?.notice, "\(name): the notice is showing", file: file, line: line)
            XCTAssertNotNil(play.hud?.returnArrow, "\(name): the return arrow is showing", file: file, line: line)
        case .playRecheck:
            guard case .play(let play)? = app.route else { return XCTFail("\(name): expected play", file: file, line: line) }
            XCTAssertTrue(play.needsRecheck && play.canConfirmSpace, "\(name): the buttons are enabled", file: file, line: line)
        case .playRelocalising:
            guard case .play(let play)? = app.route else { return XCTFail("\(name): expected play", file: file, line: line) }
            XCTAssertEqual(play.hud?.offersPlaceAgain, true, "\(name): Place again is offered", file: file, line: line)
        case .playPickUpKey:
            guard case .play(let play)? = app.route else { return XCTFail("\(name): expected play", file: file, line: line) }
            XCTAssertEqual(play.hud?.objective, Words.pickUpKey, "\(name): the key is to be picked up", file: file, line: line)
            XCTAssertFalse(play.holdsKey, "\(name): the key is not yet in hand", file: file, line: line)
        case .playKey:
            guard case .play(let play)? = app.route else { return XCTFail("\(name): expected play", file: file, line: line) }
            XCTAssertTrue(play.holdsKey, "\(name): the key is in hand", file: file, line: line)
        case .playPassMirror:
            guard case .play(let play)? = app.route else { return XCTFail("\(name): expected play", file: file, line: line) }
            XCTAssertEqual(play.hud?.objective, Words.passMirror, "\(name): the way on is the mirroring door", file: file, line: line)
        case .playMirrorDoor:
            guard case .play(let play)? = app.route else { return XCTFail("\(name): expected play", file: file, line: line) }
            XCTAssertEqual(play.hud?.objective, Words.retryLock, "\(name): the lock is to be tried again", file: file, line: line)
        case .playRetryLock:
            guard case .play(let play)? = app.route else { return XCTFail("\(name): expected play", file: file, line: line) }
            XCTAssertEqual(play.hud?.objective, Words.retryLock, "\(name): the lock is to be tried again", file: file, line: line)
            XCTAssertTrue(play.holdsKey, "\(name): the key is still in hand", file: file, line: line)
        case .playLeave:
            guard case .play(let play)? = app.route else { return XCTFail("\(name): expected play", file: file, line: line) }
            XCTAssertTrue(play.showsLeaveCard, "\(name): the leave question is showing", file: file, line: line)
        case .playCircle0:
            guard case .play(let play)? = app.route else { return XCTFail("\(name): expected play", file: file, line: line) }
            XCTAssertEqual(play.hud?.objective, Words.objective(.circlePillar(doors: 0)), "\(name): no door walked yet", file: file, line: line)
        case .playHint:
            guard case .play(let play)? = app.route else { return XCTFail("\(name): expected play", file: file, line: line) }
            XCTAssertEqual(play.hud?.hint, true, "\(name): the hint is on", file: file, line: line)
        case .playCircle1:
            guard case .play(let play)? = app.route else { return XCTFail("\(name): expected play", file: file, line: line) }
            XCTAssertEqual(play.hud?.objective, Words.objective(.circlePillar(doors: 1)), "\(name): one door walked", file: file, line: line)
        case .playDifferentPillar:
            guard case .play(let play)? = app.route else { return XCTFail("\(name): expected play", file: file, line: line) }
            XCTAssertEqual(play.hud?.message, Words.message(.differentPillar), "\(name): the different pillar is showing", file: file, line: line)
        case .playCircle3:
            guard case .play(let play)? = app.route else { return XCTFail("\(name): expected play", file: file, line: line) }
            XCTAssertEqual(play.hud?.objective, Words.objective(.circlePillar(doors: 3)), "\(name): three doors walked", file: file, line: line)
        case .playFourTurns:
            guard case .play(let play)? = app.route else { return XCTFail("\(name): expected play", file: file, line: line) }
            XCTAssertEqual(play.hud?.message, Words.message(.fourTurnsNotHome), "\(name): four doors, not home", file: file, line: line)
        case .playFiveDoors:
            guard case .play(let play)? = app.route else { return XCTFail("\(name): expected play", file: file, line: line) }
            XCTAssertEqual(play.hud?.message, Words.message(.fiveDoorsHome), "\(name): five doors, home", file: file, line: line)
        case .playFindBeacon:
            guard case .play(let play)? = app.route else { return XCTFail("\(name): expected play", file: file, line: line) }
            XCTAssertEqual(play.hud?.objective, Words.findBeacon, "\(name): the beacon is to be found", file: file, line: line)
            XCTAssertNotEqual(play.hud?.hint, true, "\(name): the hint is off", file: file, line: line)
        case .playFindBeaconHint:
            guard case .play(let play)? = app.route else { return XCTFail("\(name): expected play", file: file, line: line) }
            XCTAssertEqual(play.hud?.objective, Words.findBeacon, "\(name): the beacon is to be found", file: file, line: line)
            XCTAssertEqual(play.hud?.hint, true, "\(name): the hint is on", file: file, line: line)
        case .playReturnHome:
            guard case .play(let play)? = app.route else { return XCTFail("\(name): expected play", file: file, line: line) }
            XCTAssertEqual(play.hud?.objective, Words.returnHome, "\(name): the beacon is found", file: file, line: line)
            XCTAssertNotEqual(play.hud?.hint, true, "\(name): the hint is off", file: file, line: line)
        case .playReturnHomeHint:
            guard case .play(let play)? = app.route else { return XCTFail("\(name): expected play", file: file, line: line) }
            XCTAssertEqual(play.hud?.objective, Words.returnHome, "\(name): the beacon is found", file: file, line: line)
            XCTAssertEqual(play.hud?.hint, true, "\(name): the hint is on", file: file, line: line)
        case .endBent:
            guard case .play(let play)? = app.route else { return XCTFail("\(name): expected play", file: file, line: line) }
            XCTAssertTrue(play.completed && play.level == .bent, "\(name): Bent is complete", file: file, line: line)
        case .wander:
            guard case .play(let play)? = app.route else { return XCTFail("\(name): expected play", file: file, line: line) }
            XCTAssertTrue(play.level == .bent && !play.completed, "\(name): Bent is played freely", file: file, line: line)
            XCTAssertNil(play.hud?.objective, "\(name): no objective is set", file: file, line: line)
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

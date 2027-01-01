import BentAR
import BentLevels
import BentUI
import BentWorld
import XCTest

final class WordsTests: XCTestCase {
    func testEveryObjectiveButWanderingSaysSomethingOfItsOwn() {
        let objectives: [Objective] = [.putDownLantern, .findLantern, .pickUpKey, .openLock, .passMirror, .retryLock,
                                       .circlePillar(doors: 0), .circlePillar(doors: 1), .findBeacon, .returnHome]
        for shown in [true, false] {
            XCTAssertEqual(Set(objectives.compactMap { Words.objective($0, shown: shown) }).count, objectives.count)
        }
        XCTAssertNil(Words.objective(.wander))
        XCTAssertNil(Words.message(.levelComplete))
    }

    func testTheDoorwaysWalkedAreCountedInWords() {
        XCTAssertTrue(Words.objective(.circlePillar(doors: 1))!.hasPrefix("1 doorway "))
        XCTAssertTrue(Words.objective(.circlePillar(doors: 2))!.hasPrefix("2 doorways "))
    }

    /// The lantern is first walked away from, then walked up to.
    func testTheLanternsLineFollowsWhatComesNext() {
        XCTAssertEqual(Words.objective(.findLantern, next: .doorway(.east)), Words.leaveLantern)
        XCTAssertEqual(Words.objective(.findLantern, next: .doorway(.east), shown: true), Words.leaveLanternByPath)
        XCTAssertEqual(Words.objective(.findLantern, next: .object(Vec2(1, 1))), Words.lanternAgain)
    }

    /// With the arrows hidden, no step tells the player to follow them.
    func testOnlyTheShownWayIsSpokenOf() {
        let objectives: [Objective] = [.putDownLantern, .findLantern, .pickUpKey, .openLock, .passMirror, .retryLock,
                                       .circlePillar(doors: 0), .circlePillar(doors: 1), .findBeacon, .returnHome]
        for objective in objectives {
            XCTAssertFalse(Words.objective(objective, next: .doorway(.east))!.contains("arrow"), "\(objective)")
        }
    }

    func testVerbsAreOnlyForTheActions() {
        XCTAssertEqual(Words.verb(.putDownLantern), "Put down lantern")
        XCTAssertEqual(Words.verb(.pickUpKey), "Pick up key")
        XCTAssertEqual(Words.verb(.openLock), "Try key")
        XCTAssertEqual(Words.verb(.passMirror), "Try key")
        XCTAssertEqual(Words.verb(.retryLock), "Try key")
        XCTAssertNil(Words.verb(.findBeacon))
    }

    func testLengthsAreInMetresToOneDecimalPlace() {
        XCTAssertEqual(Words.metres(2.7), "2.7 m")
        XCTAssertEqual(Words.metres(3), "3.0 m")
    }

    func testEachReasonForPoorTrackingHasItsOwnAdvice() {
        let reasons: [TrackingLoss] = [.tooPlain, .tooFast, .starting, .relocalising, .limited]
        XCTAssertEqual(Set(reasons.map(Words.tracking)).count, reasons.count)
    }

    /// The game is also played outside. Only the virtual rooms have rooms and floors.
    func testNoLineAboutTheRealWorldSaysFloorOrRoom() {
        let notices: [SafetyNotice] = [.slowDown, .outsidePlayArea, .checkSpace, .returnToCell(GridCell(x: 0, y: 0))]
            + TrackingLoss.allCases.map(SafetyNotice.trackingLost)
        let lines = notices.map(Words.notice) + [
            Words.edgeOfSpace, Words.stepIntoGrid, Words.firstRun, Words.peekHint, Words.aimSquare, Words.smaller,
            Words.larger, Words.smallerSquare, Words.largerSquare, Words.placeIt, Words.confirmQuestion, Words.itsClear,
            Words.moveIt, Words.trackingJumped, Words.placeAgain, Words.placeAgainAndRestart, Words.itsFine,
            Words.cameraDenied, Words.cameraFailed, Words.mirrorHandsLine, Words.mirrorHandsStill,
            Words.mirrorHandsRestored, Words.mirrorHandsLostTracking,
        ]
        for line in lines {
            for word in ["floor", "room"] {
                XCTAssertFalse(line.lowercased().contains(word), "\"\(line)\" says \(word)")
            }
        }
    }

    func testEveryLevelHasANameLineAndEndCard() {
        XCTAssertEqual(LevelKind.allCases.map(Words.levelName), ["Loop", "Flip", "Bent"])
        for level in LevelKind.allCases {
            XCTAssertFalse(Words.levelLine(level).isEmpty)
            XCTAssertFalse(Words.endCard(level).isEmpty)
        }
    }

    func testEachWanderButtonNamesItsLevel() {
        XCTAssertEqual(LevelKind.allCases.map(Words.wander), ["Wander Loop", "Wander Flip", "Wander Bent"])
    }
}

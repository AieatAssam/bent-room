import BentAR
import BentLevels
import BentUI
import BentWorld
import XCTest

final class WordsTests: XCTestCase {
    func testEveryNoticeSaysWhatToDo() {
        XCTAssertEqual(Words.notice(.slowDown), "Slow down")
        XCTAssertEqual(Words.notice(.trackingLost), "Tracking lost. Hold still.")
        XCTAssertEqual(Words.notice(.outsidePlayArea), "Step back into the play area")
        XCTAssertEqual(Words.notice(.returnToCell(GridCell(x: 0, y: 0))), "Walls aren't real. Go back.")
        XCTAssertEqual(Words.firstRun, "Stop if you feel dizzy. Do not play near stairs, roads or water.")
    }

    func testObjectivesAndMessages() {
        XCTAssertEqual(Words.objective(.putDownLantern), "Put down the lantern")
        XCTAssertEqual(Words.objective(.circlePillar(doors: 0)), "Walk round one pillar")
        XCTAssertEqual(Words.objective(.circlePillar(doors: 3)), "Walk round one pillar. Doors so far: 3")
        XCTAssertNil(Words.objective(.wander))
        XCTAssertEqual(Words.message(.keyDoesNotFit), "The key is a mirror image. It doesn't fit.")
        XCTAssertEqual(Words.message(.fourTurnsNotHome), "Four turns, and you're not home.")
        XCTAssertNil(Words.message(.levelComplete))
    }

    func testVerbsAreOnlyForTheActions() {
        XCTAssertEqual(Words.verb(.putDownLantern), "Put down")
        XCTAssertEqual(Words.verb(.pickUpKey), "Pick up")
        XCTAssertEqual(Words.verb(.openLock), "Try key")
        XCTAssertNil(Words.verb(.findBeacon))
    }

    func testSetupLinesGiveTheLengthAndTheSizes() {
        XCTAssertEqual(Words.walking(metres: 2.36), "Walk along two full sides. 2.4 m so far")
        XCTAssertEqual(Words.walking(metres: 0), "Walk along two full sides. 0.0 m so far")
        XCTAssertEqual(Words.tooSmall(width: 2.2, depth: 1.9, needed: 2.7),
                       "The space is 2.2 by 1.9 m. This level needs 2.7 m square.")
        XCTAssertEqual(Words.levelsThatFit([.loop, .flip]), "Levels that fit: Loop, Flip")
        XCTAssertEqual(Words.confirmQuestion, "Is the grid clear of steps, furniture, pets and children?")
        XCTAssertEqual(Words.itsClear, "It's clear")
        XCTAssertEqual(Words.measureAgainButton, "Measure again")
    }

    func testEveryLevelHasANameLineAndEndCard() {
        XCTAssertEqual(LevelKind.allCases.map(Words.levelName), ["Loop", "Flip", "Bent"])
        for level in LevelKind.allCases {
            XCTAssertFalse(Words.levelLine(level).isEmpty)
            XCTAssertFalse(Words.endCard(level).isEmpty)
        }
    }
}

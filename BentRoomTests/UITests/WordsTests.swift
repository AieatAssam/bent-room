import BentAR
import BentLevels
import BentUI
import BentWorld
import XCTest

final class WordsTests: XCTestCase {
    func testEveryNoticeSaysWhatToDo() {
        XCTAssertEqual(Words.notice(.slowDown), "Slow down")
        XCTAssertEqual(Words.notice(.trackingLost(.limited)), "Stand still and look around slowly.")
        XCTAssertEqual(Words.notice(.outsidePlayArea), "Step back into your clear space")
        XCTAssertEqual(Words.notice(.returnToCell(GridCell(x: 0, y: 0))), "No way through there. Follow the arrow back.")
        XCTAssertEqual(Words.notice(.checkSpace), "The grid may have moved. Does it still match your floor?")
        XCTAssertEqual(Words.itMatches, "It matches")
        XCTAssertEqual(Words.measureAgainButton, "Measure again")
        XCTAssertEqual(Words.firstRun, "Stop if you feel dizzy. Do not play near stairs, roads or water.")
    }

    func testObjectivesAndMessages() {
        XCTAssertEqual(Words.objective(.putDownLantern), "Put down the lantern")
        XCTAssertEqual(Words.objective(.findLantern), "Leave it here. Go through a door without a railing and find it again.")
        XCTAssertEqual(Words.objective(.pickUpKey), "Pick up the orange key")
        XCTAssertEqual(Words.objective(.openLock), "Try it in the lock")
        XCTAssertEqual(Words.objective(.passMirror), "The key is backwards. Go through the door where the floor sign is reversed.")
        XCTAssertEqual(Words.objective(.retryLock), "Now try the lock")
        XCTAssertEqual(Words.objective(.circlePillar(doors: 0)), "This room is home. Walk round the ringed pillar until you're back.")
        XCTAssertEqual(Words.objective(.circlePillar(doors: 1)), "Round the pillar: 1 door")
        XCTAssertEqual(Words.objective(.circlePillar(doors: 2)), "Round the pillar: 2 doors")
        XCTAssertEqual(Words.objective(.findBeacon), "Find the orange beacon")
        XCTAssertEqual(Words.objective(.returnHome), "Beacon found. Follow your thread home, or find a shorter way.")
        XCTAssertNil(Words.objective(.wander))
        XCTAssertEqual(Words.message(.fourTurnsNotHome), "Four doors, and you're not home. Keep going.")
        XCTAssertEqual(Words.message(.fiveDoorsHome), "Five doors, and you're home.")
        XCTAssertEqual(Words.message(.differentPillar), "Different pillar. Counting again.")
        XCTAssertNil(Words.message(.levelComplete))
    }

    func testVerbsAreOnlyForTheActions() {
        XCTAssertEqual(Words.verb(.putDownLantern), "Put down lantern")
        XCTAssertEqual(Words.verb(.pickUpKey), "Pick up key")
        XCTAssertEqual(Words.verb(.openLock), "Try key")
        XCTAssertEqual(Words.verb(.passMirror), "Try key")
        XCTAssertEqual(Words.verb(.retryLock), "Try key")
        XCTAssertNil(Words.verb(.findBeacon))
    }

    func testSetupLinesGiveTheLengthAndTheSizes() {
        XCTAssertEqual(Words.walkedSides([2.4, 1.1]), "2.4 m, then 1.1 m")
        XCTAssertEqual(Words.walkedSides([1.7]), "1.7 m")
        XCTAssertNil(Words.walkedSides([]))
        XCTAssertEqual(Words.standAtCorner(needing: 2.7), "Stand at a corner of a clear space, at least 2.7 by 2.7 m.")
        XCTAssertEqual(Words.pointAtFloor, "Point the camera at the floor.")
    }

    func testTheTooSmallCardRoundsTheMeasuredSizeDownAndSaysWhichLevelsFit() {
        XCTAssertEqual(Words.tooSmall(width: 1.6, depth: 1.6, needed: 2.0, levelsFit: false),
                       "This space is 1.6 by 1.6 m. You need 2.0 by 2.0 m.")
        XCTAssertEqual(Words.tooSmall(width: 1.96, depth: 2.2, needed: 2.0, levelsFit: true),
                       "This space is 1.9 by 2.2 m. You need 2.0 by 2.0 m.\nThese levels fit:")
        XCTAssertEqual(Words.tooSmall(width: 2.69, depth: 2.69, needed: 2.7, levelsFit: false),
                       "This space is 2.6 by 2.6 m. You need 2.7 by 2.7 m.")
        XCTAssertEqual(Words.confirmQuestion, "Look round the grid on the floor. Is it clear of steps, furniture, pets and children?")
        XCTAssertEqual(Words.itsClear, "It's clear")
        XCTAssertEqual(Words.walkNotUnderstood, "That wasn't two full sides. Start again.")
        XCTAssertEqual(Words.measureAgainButton, "Measure again")
    }

    func testEveryLevelHasANameLineAndEndCard() {
        XCTAssertEqual(LevelKind.allCases.map(Words.levelName), ["Loop", "Flip", "Bent"])
        XCTAssertEqual(Words.levelLine(.bent), "A house where walking round a pillar doesn't bring you home.")
        XCTAssertEqual(Words.endCard(.bent), "Home again. You can now wander all three levels.")
        for level in LevelKind.allCases {
            XCTAssertFalse(Words.levelLine(level).isEmpty)
            XCTAssertFalse(Words.endCard(level).isEmpty)
        }
    }

    func testEachWanderButtonNamesItsLevel() {
        XCTAssertEqual(LevelKind.allCases.map(Words.wander), ["Wander Loop", "Wander Flip", "Wander Bent"])
    }

    func testTheLoopLineAndTheCopyOfTheNewLinesAreUsed() {
        XCTAssertEqual(Words.levelLine(.loop), "Walk straight on and you come back.")
        XCTAssertEqual(Words.tracking(.relocalising), "Point the camera back at where your square was.")
        XCTAssertEqual(Words.mirrorHandsLine, "Your camera, mirrored. Have pen and paper ready.")
        XCTAssertEqual(Words.leaveQuestion, "Leave this level? You'll lose your place.")
        XCTAssertEqual(Words.firstRunIntro, "You play by walking. The screen is your window into the rooms.")
    }
}

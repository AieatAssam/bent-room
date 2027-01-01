import BentAR
import BentLevels
import BentUI
import BentWorld
import XCTest

final class WordsTests: XCTestCase {
    func testEveryNoticeSaysWhatToDo() {
        XCTAssertEqual(Words.notice(.slowDown), "Slow down")
        XCTAssertEqual(Words.notice(.trackingLost(.limited)), "Stand still and look around slowly.")
        XCTAssertEqual(Words.notice(.outsidePlayArea), "Step back into your square")
        XCTAssertEqual(Words.notice(.returnToCell(GridCell(x: 0, y: 0))), "No way through there. Follow the arrow back.")
        XCTAssertEqual(Words.notice(.checkSpace), "The square may have moved. Is it still on clear ground?")
        XCTAssertEqual(Words.itsFine, "It's fine")
        XCTAssertEqual(Words.placeAgain, "Place again")
        XCTAssertEqual(Words.placeAgainAndRestart, "Place again and restart")
        XCTAssertEqual(Words.edgeOfSpace, "Edge of your square")
        XCTAssertEqual(Words.stepIntoGrid, "Stand in the middle of one of the small squares")
        XCTAssertEqual(Words.peekHint, "Hold the screen to see the real world")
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

    func testSetupSaysWhatToDoOneStepAtATime() {
        XCTAssertEqual(Words.aimSquare, "Turn until the square sits on clear, flat ground.")
        XCTAssertEqual([Words.smaller, Words.larger, Words.placeIt], ["Smaller", "Larger", "Place it here"])
        XCTAssertEqual([Words.smallerSquare, Words.largerSquare], ["Smaller square", "Larger square"])
        XCTAssertEqual(Words.confirmQuestion,
                       "Walk round it if you need to. Is it clear of steps, furniture, roads, pets and children?")
        XCTAssertEqual([Words.itsClear, Words.moveIt], ["It's clear", "Move it"])
        XCTAssertEqual(Words.trackingJumped, "Tracking jumped. Place the square again.")
        XCTAssertEqual(Words.metres(2.7), "2.7 m")
        XCTAssertEqual(Words.metres(3), "3.0 m")
    }

    func testEachReasonForPoorTrackingHasItsOwnAdvice() {
        XCTAssertEqual(Words.tracking(.tooPlain), "Too dark or too plain here. Point at ground with some detail.")
        XCTAssertEqual(Words.tracking(.tooFast), "Move the device more slowly.")
        XCTAssertEqual(Words.tracking(.starting), "Look around slowly.")
        XCTAssertEqual(Words.tracking(.relocalising), "Point the camera back at where your square was.")
        for loss in [TrackingLoss.limited, .unavailable] {
            XCTAssertEqual(Words.tracking(loss), "Stand still and look around slowly.")
        }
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
        XCTAssertEqual(Words.mirrorHandsLine, "Your camera, mirrored. Have pen and paper ready.")
        XCTAssertEqual(Words.leaveQuestion, "Leave this level? You'll lose your place.")
        XCTAssertEqual(Words.tourWalking, "You play by walking. The screen is your window into the rooms.")
        XCTAssertEqual(Words.cardPosition(2, of: 4), "2 of 4")
    }
}

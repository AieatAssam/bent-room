import BentAR
import BentLevels
import BentRender
import BentWorld
import XCTest

final class LoopLevelTests: XCTestCase {
    /// The lantern is put down 0.2 m east and 0.1 m south of the room's centre.
    private let putDownSpot = Vec2(0.8, 0.5)

    func testLanternIsPutDownAtThePlayersPlaceInTheRoom() {
        var walk = TestWalk(level: .loop, area: twoByTwo, start: Vec2(0.6, 0.6))
        walk.walk(through: [putDownSpot])
        let frame = walk.act(.primary)
        XCTAssertEqual(frame.objective, .findLantern)
        XCTAssertTrue(frame.sounds.contains(.putDown))
        guard let lantern = prop(PropKeys.lantern, in: frame) else {
            return XCTFail("the lantern should be in the room")
        }
        XCTAssertEqual(lantern.room, RoomID(0))
        // The room plan point is the player's position relative to the room centre (0.6, 0.6); 3D is (x, 0, -y).
        let planPoint = walk.position - Vec2(0.6, 0.6)
        XCTAssertEqual(lantern.transform.columns[3].x, Float(planPoint.x), accuracy: 1e-5)
        XCTAssertEqual(lantern.transform.columns[3].y, 0, accuracy: 1e-5)
        XCTAssertEqual(lantern.transform.columns[3].z, Float(-planPoint.y), accuracy: 1e-5)
    }

    func testWalkingBackToTheLanternInTheSameCellDoesNotComplete() {
        var walk = TestWalk(level: .loop, area: twoByTwo, start: Vec2(0.6, 0.6))
        walk.walk(through: [putDownSpot])
        walk.act(.primary)
        // (0.5, 0.5) is 0.3 m from the lantern, within reach, but still in the same cell.
        walk.walk(through: [Vec2(0.3, 0.3), Vec2(0.5, 0.5)])
        XCTAssertFalse(walk.frames.contains { $0.completed })
        XCTAssertEqual(walk.frames.last?.objective, .findLantern)
    }

    func testFindingTheLanternFromAnotherCellCompletesTheLevel() {
        var walk = TestWalk(level: .loop, area: twoByTwo, start: Vec2(0.6, 0.6))
        walk.walk(through: [putDownSpot])
        walk.act(.primary)
        walk.walk(through: [Vec2(0.5, 0.5), Vec2(1.2, 0.6)])
        XCTAssertFalse(walk.frames.contains { $0.completed }, "crossing the doorway alone is not enough")
        walk.walk(through: [Vec2(1.8, 0.6)])
        XCTAssertEqual(walk.frames.last?.completed, true)
        XCTAssertEqual(walk.frames.last?.objective, .wander)
        XCTAssertTrue(walk.frames.contains { $0.message == .levelComplete })
    }
}

final class FlipLevelTests: XCTestCase {
    /// The key's resting place on the floor, in play-area coordinates: the start cell's centre
    /// (0.6, 0.6) plus the key's plan offset (0.20, -0.20) × 1.2 m.
    private let keySpot = Vec2(0.84, 0.36)
    /// The lock's place in the start cell: (0.36, 0.84), offset (-0.20, 0.20) × 1.2 m from the centre.
    private let lockSpot = Vec2(0.36, 0.84)
    /// The lock in the mirrored column, on the other side of the doorway: offset (-0.20, -0.20) × 1.2 m.
    private let mirroredLockSpot = Vec2(1.56, 0.36)
    /// The key in the mirrored column: offset (0.20, 0.20) × 1.2 m from the mirrored cell's centre.
    private let mirroredKeySpot = Vec2(2.04, 0.84)
    private let doorway = Vec2(1.2, 0.6)
    private let mirroredCentre = Vec2(1.8, 0.6)
    private let startCentre = Vec2(0.6, 0.6)

    func testKeyRestsOnItsStandUntilPickedUp() {
        var walk = TestWalk(level: .flip, area: twoByTwo, start: startCentre)
        guard let key = prop(PropKeys.key, in: walk.frames[0]), let stand = prop(PropKeys.keyStand, in: walk.frames[0]) else {
            return XCTFail("the key should rest on its stand in the room from the start")
        }
        XCTAssertEqual(key.transform.columns[3].y, 1.0, accuracy: 1e-5, "the key rests 1.0 m up")
        XCTAssertEqual(stand.transform.columns[3].y, 0, accuracy: 1e-5, "the stand stands on the floor")
        XCTAssertEqual(stand.transform.columns[3].x, key.transform.columns[3].x, accuracy: 1e-5, "the stand is under the key")
        XCTAssertEqual(stand.transform.columns[3].z, key.transform.columns[3].z, accuracy: 1e-5, "the stand is under the key")
        walk.walk(through: [keySpot])
        let picked = walk.act(.primary)
        XCTAssertEqual(picked.heldItem, PropKeys.key)
        XCTAssertNil(prop(PropKeys.key, in: picked))
        XCTAssertNil(prop(PropKeys.keyStand, in: picked), "the stand goes with the key")
        XCTAssertEqual(picked.objective, .openLock)
    }

    func testKeyIsOfferedOnlyWhenItIsWithinReachAndInView() {
        var walk = TestWalk(level: .flip, area: twoByTwo, start: startCentre)
        XCTAssertFalse(walk.frames[0].canAct, "the key is 45 degrees to the side of the way the phone faces")
        walk.heading = Vec2(1, -1) * (1 / 2.0.squareRoot())
        XCTAssertTrue(walk.send().canAct, "turned to face the key")

        // 0.6 m north of the key, facing it: within the 0.70 m reach.
        walk.walk(through: [Vec2(0.84, 0.96)])
        walk.heading = Vec2(0, -1)
        XCTAssertTrue(walk.send().canAct, "0.6 m away and facing it")

        // 0.8 m north of the key, facing it: beyond the reach.
        walk.walk(through: [Vec2(0.84, 1.16)])
        walk.heading = Vec2(0, -1)
        XCTAssertFalse(walk.send().canAct, "0.8 m away is too far")
    }

    func testKeyIsNotOfferedFromNearbyWhenThePhoneFacesAway() {
        var walk = TestWalk(level: .flip, area: twoByTwo, start: startCentre)
        walk.walk(through: [Vec2(0.84, 0.96)])
        walk.heading = Vec2(1, 0)
        XCTAssertFalse(walk.send().canAct, "0.6 m away, but the phone faces east")
    }

    func testKeyNeverFitsInThePickUpColumnFromAnySideOfTheLock() {
        // Four sides of the lock, each time facing it from that side.
        for side in [Vec2(1, 0), Vec2(0, 1), Vec2(-1, 0), Vec2(0, -1)] {
            var walk = TestWalk(level: .flip, area: twoByTwo, start: startCentre)
            walk.walk(through: [keySpot])
            walk.act(.primary)
            walk.walk(through: [lockSpot + side * 0.2])
            let frame = walk.act(.primary, facing: -side)
            XCTAssertTrue(frame.sounds.contains(.refuse), "from the side \(side)")
            XCTAssertFalse(frame.completed, "from the side \(side)")
            XCTAssertEqual(frame.objective, .passMirror)
            // The key cannot fit until the room has flipped, so the button does not compete with the way on.
            XCTAssertFalse(walk.send().canAct)
        }
    }

    func testARefusalSaysWhichDoorToTakeAndTheAdviceStaysUntilThePlayerHasGone() {
        var walk = TestWalk(level: .flip, area: twoByTwo, start: startCentre)
        walk.walk(through: [keySpot])
        walk.act(.primary)
        walk.walk(through: [lockSpot])
        let refused = walk.act(.primary)
        XCTAssertEqual(refused.objective, .passMirror)
        XCTAssertEqual(refused.message, nil, "the advice is the objective, so it does not fade")

        for _ in 0..<(4 * 60) {
            walk.send()
        }
        XCTAssertEqual(walk.frames.last?.objective, .passMirror, "still the same advice four seconds later")

        walk.walk(through: [doorway, mirroredCentre])
        XCTAssertEqual(walk.frames.last?.objective, .retryLock, "through the mirroring door, the lock can be tried again")
        walk.walk(through: [mirroredLockSpot])
        walk.act(.primary)
        XCTAssertEqual(changes(walk.frames.map(\.objective)),
                       [.pickUpKey, .openLock, .passMirror, .retryLock, .wander])
    }

    func testKeyFitsTheLockInTheOtherColumn() {
        var walk = TestWalk(level: .flip, area: twoByTwo, start: startCentre)
        walk.walk(through: [keySpot])
        walk.act(.primary)
        walk.walk(through: [lockSpot])
        walk.walk(through: [doorway, mirroredCentre, mirroredLockSpot])
        XCTAssertEqual(walk.session.state?.mirrored, true)
        let frame = walk.act(.primary)
        XCTAssertTrue(frame.completed)
        XCTAssertTrue(frame.sounds.contains(.success))
        XCTAssertEqual(count(.refuse, in: walk.frames), 0)
    }

    func testKeyPickedInTheMirroredColumnFitsTheUnmirroredLock() {
        var walk = TestWalk(level: .flip, area: twoByTwo, start: startCentre)
        walk.walk(through: [doorway, mirroredCentre])
        XCTAssertEqual(walk.session.state?.mirrored, true)
        walk.walk(through: [mirroredKeySpot])
        let picked = walk.act(.primary)
        XCTAssertEqual(picked.heldItem, PropKeys.key)
        walk.walk(through: [doorway, startCentre, lockSpot])
        XCTAssertEqual(walk.session.state?.mirrored, false)
        let frame = walk.act(.primary)
        XCTAssertTrue(frame.completed)
        XCTAssertEqual(count(.refuse, in: walk.frames), 0)
    }
}

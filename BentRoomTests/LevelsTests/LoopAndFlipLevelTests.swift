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
    /// (0.6, 0.6) plus the key's plan offset (0.30, -0.30) × 1.2 m.
    private let keySpot = Vec2(0.96, 0.24)
    /// The lock's place in the start cell: (0.24, 0.96). The mirrored column's lock lies at (1.44, 0.24).
    private let lockSpot = Vec2(0.24, 0.96)
    private let mirroredLockSpot = Vec2(1.44, 0.24)
    /// The key in the mirrored column: the mirror flips the room's y, so the offset is (0.36, 0.36).
    private let mirroredKeySpot = Vec2(2.16, 0.96)
    private let doorway = Vec2(1.2, 0.6)
    private let mirroredCentre = Vec2(1.8, 0.6)
    private let startCentre = Vec2(0.6, 0.6)

    func testKeyIsOnTheShelfUntilPickedUp() {
        var walk = TestWalk(level: .flip, area: twoByTwo, start: startCentre)
        guard let shelf = prop(PropKeys.key, in: walk.frames[0]) else {
            return XCTFail("the key should rest in the room from the start")
        }
        XCTAssertEqual(shelf.transform.columns[3].y, 1.0, accuracy: 1e-5, "the key rests 1.0 m up")
        walk.walk(through: [keySpot])
        let picked = walk.act(.primary)
        XCTAssertEqual(picked.heldItem, PropKeys.key)
        XCTAssertNil(prop(PropKeys.key, in: picked))
        XCTAssertEqual(picked.objective, .openLock)
    }

    func testKeyCannotBePickedUpFromTheCentreOfTheStartCell() {
        for cellSize in [1.0, 1.2, 1.5] {
            let area = PlayArea(grid: PlayGrid(columns: 2, rows: 2), cellSize: cellSize)
            let walk = TestWalk(level: .flip, area: area, start: area.centre(of: GridCell(x: 0, y: 0)))
            XCTAssertFalse(walk.frames[0].canAct, "the key is out of reach at cell size \(cellSize)")
        }
    }

    func testKeyNeverFitsInThePickUpColumnHoweverThePlayerTurns() {
        var walk = TestWalk(level: .flip, area: twoByTwo, start: startCentre)
        walk.walk(through: [keySpot])
        walk.act(.primary)
        walk.walk(through: [lockSpot])
        for facing in [Vec2(1, 0), Vec2(0, 1), Vec2(-1, 0), Vec2(0, -1)] {
            let frame = walk.act(.primary, facing: facing)
            XCTAssertTrue(frame.sounds.contains(.refuse), "facing \(facing)")
            XCTAssertFalse(frame.completed, "facing \(facing)")
        }
        XCTAssertEqual(count(.refuse, in: walk.frames), 4)
        XCTAssertEqual(walk.frames.last?.objective, .openLock)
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

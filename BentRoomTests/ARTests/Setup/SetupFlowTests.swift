import BentAR
import BentWorld
import XCTest

final class SetupFlowTests: XCTestCase {
    private let north = Vec2(0, 1)

    func testTheSquareFollowsThePlayerUntilItIsPlacedThenStays() throws {
        var flow = SetupFlow(level: .loop)
        XCTAssertNil(flow.square, "there is nowhere to draw it before the first pose")
        flow.place()
        XCTAssertEqual(flow.state, .aiming, "nothing is placed before the first pose")

        flow.aim(from: Vec2(1, 0), heading: north)
        let first = try XCTUnwrap(flow.square)
        flow.aim(from: Vec2(3, 1), heading: Vec2(1, 0))
        let second = try XCTUnwrap(flow.square)
        XCTAssertNotEqual(first, second)

        flow.place()
        XCTAssertEqual(flow.state, .placed(second), "it is placed exactly where it was drawn")
        flow.aim(from: Vec2(0, 0), heading: north)
        XCTAssertEqual(flow.square, second, "walking round it does not move it")
        flow.confirmClear()
        XCTAssertEqual(flow.state, .ready(second))
    }

    func testClearIsOnlySaidOfAPlacedSquare() {
        var flow = SetupFlow(level: .bent)
        flow.aim(from: .zero, heading: north)
        flow.confirmClear()
        XCTAssertEqual(flow.state, .aiming)
    }

    func testMoveItLetsTheSquareFollowAgainAtTheSizeThePlayerChose() throws {
        var flow = SetupFlow(level: .loop)
        flow.aim(from: .zero, heading: north)
        flow.grow()
        flow.place()
        flow.moveIt()
        XCTAssertEqual(flow.state, .aiming)
        flow.aim(from: Vec2(2, 2), heading: Vec2(-1, 0))
        flow.place()
        XCTAssertEqual(flow.state, .placed(PlacedSquare(nearEdgeMiddle: Vec2(2, 2), heading: Vec2(-1, 0), side: 2.2)))
    }

    func testTheSizeStepsThroughEveryCellSizeOfEachLevelWithoutDrift() {
        let sides: [LevelKind: [Double]] = [
            .loop: [2.0, 2.2, 2.4, 2.6, 2.8, 3.0],
            .flip: [2.0, 2.2, 2.4, 2.6, 2.8, 3.0],
            .bent: [2.7, 3.0, 3.3, 3.6, 3.9, 4.2, 4.5],
        ]
        for level in LevelKind.allCases {
            var flow = SetupFlow(level: level)
            flow.aim(from: .zero, heading: north)
            XCTAssertEqual(flow.side, level.startingCell * Double(level.gridSide), accuracy: 1e-9, "\(level) starts at its starting size")
            while flow.canShrink { flow.shrink() }
            XCTAssertFalse(flow.canShrink, "\(level) reaches its smallest")
            var seen = [flow.side]
            // Up and down three times, so that any drift would add up.
            for _ in 0..<3 {
                seen = [flow.side]
                while flow.canGrow {
                    flow.grow()
                    seen.append(flow.side)
                    XCTAssertEqual(flow.square?.side, flow.side, "the square drawn has the size shown")
                }
                flow.grow()
                XCTAssertEqual(flow.side, seen.last, "no step past the largest")
                while flow.canShrink { flow.shrink() }
            }
            XCTAssertEqual(seen, sides[level], "\(level)")
        }
    }

    func testEachLevelStartsAtItsStartingCellInsideItsRange() {
        for level in LevelKind.allCases {
            var flow = SetupFlow(level: level)
            flow.aim(from: .zero, heading: north)
            XCTAssertTrue(level.cellRange.contains(level.startingCell), "\(level) starts inside its range")
            XCTAssertEqual(flow.side, level.startingCell * Double(level.gridSide), accuracy: 1e-9, "\(level)")
            XCTAssertEqual(flow.square?.side ?? 0, flow.side, accuracy: 1e-9, "\(level) draws the size shown")
        }
    }

    func testEverySizeGivesCellsTheLevelAllows() throws {
        for level in LevelKind.allCases {
            var flow = SetupFlow(level: level)
            flow.aim(from: .zero, heading: north)
            while true {
                let (area, _) = try XCTUnwrap(playArea(for: level, in: try XCTUnwrap(flow.square)))
                XCTAssertTrue(level.cellRange.contains(area.cellSize), "\(level) at \(flow.side) m")
                XCTAssertEqual(area.width, flow.side, accuracy: 1e-9)
                guard flow.canGrow else { break }
                flow.grow()
            }
        }
    }

    func testTheSizeIsFixedOnceTheSquareIsPlaced() {
        var flow = SetupFlow(level: .loop)
        flow.aim(from: .zero, heading: north)
        flow.place()
        XCTAssertFalse(flow.canGrow)
        flow.grow()
        XCTAssertEqual(flow.square?.side, 2.0)
    }

    func testAKeptSquareIsPlacedWhenTheLevelFitsAndAimedAgainWhenItDoesNot() {
        let kept = PlacedSquare(nearEdgeMiddle: Vec2(1, 1), heading: north, side: 2.6)
        XCTAssertEqual(SetupFlow(level: .flip, kept: kept).state, .placed(kept))
        let bent = SetupFlow(level: .bent, kept: kept)
        XCTAssertEqual(bent.state, .aiming)
        XCTAssertEqual(bent.side, 2.7)
    }
}

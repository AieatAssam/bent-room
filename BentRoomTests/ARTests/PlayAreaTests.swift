import BentAR
import BentWorld
import XCTest

final class PlayAreaTests: XCTestCase {
    /// Three cells of 1.002 m. A point just inside the far edge divides by the cell size to exactly 3.0,
    /// which used to index one past the last column.
    func testAPointJustInsideTheFarEdgeIsInTheLastCell() {
        let area = PlayArea(grid: PlayGrid(columns: 3, rows: 3), cellSize: 1.002)
        let edge = area.width.nextDown
        XCTAssertEqual(area.cell(containing: Vec2(edge, edge)), GridCell(x: 2, y: 2))
        XCTAssertEqual(area.cell(containing: Vec2(edge, 0)), GridCell(x: 2, y: 0))
        XCTAssertEqual(area.cell(containing: Vec2(0, area.depth.nextDown)), GridCell(x: 0, y: 2))
    }

    func testPointsOutsideTheAreaHaveNoCell() {
        let area = PlayArea(grid: PlayGrid(columns: 3, rows: 3), cellSize: 1.002)
        XCTAssertNil(area.cell(containing: Vec2(area.width, 1)))
        XCTAssertNil(area.cell(containing: Vec2(-0.001, 1)))
    }

    func testTheNearestEdgeIsTheOneWithTheSmallestDistanceAndPointsOutOfTheArea() {
        let area = PlayArea(grid: PlayGrid(columns: 2, rows: 2), cellSize: 1.2)
        let west = area.nearestEdge(to: Vec2(0.3, 1.0))
        XCTAssertEqual(west.distance, 0.3, accuracy: 1e-12)
        XCTAssertEqual(west.outward, Vec2(-1, 0))
        let north = area.nearestEdge(to: Vec2(1.0, 2.0))
        XCTAssertEqual(north.distance, 0.4, accuracy: 1e-12)
        XCTAssertEqual(north.outward, Vec2(0, 1))
        let outside = area.nearestEdge(to: Vec2(2.6, 1.0))
        XCTAssertEqual(outside.distance, -0.2, accuracy: 1e-12)
        XCTAssertEqual(outside.outward, Vec2(1, 0))
    }
}

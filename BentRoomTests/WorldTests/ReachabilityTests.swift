import XCTest
import BentWorld

final class ReachabilityTests: XCTestCase {
    func testBentRoomsReachableOnTwoByTwoGridFromAnyCellIsFive() {
        let graph = HyperbolicGraph()
        let grid = PlayGrid(columns: 2, rows: 2)
        for cell in grid.cells {
            let start = PlayerState(room: graph.start, cell: cell)
            let rooms = Reachability.fewestDoors(from: start, in: graph, grid: grid)
            XCTAssertEqual(rooms.count, 5, "start cell \(cell)")
        }
    }
}

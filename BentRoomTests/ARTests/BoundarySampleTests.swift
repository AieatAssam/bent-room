import XCTest
import BentWorld
import BentAR

final class BoundarySampleTests: XCTestCase {
    /// A sample that lands exactly on the line between two cells belongs to the next cell,
    /// and must still count as walking through the doorway.
    func testASampleExactlyOnTheDoorwayLineStillCrosses() {
        let area = PlayArea(grid: PlayGrid(columns: 3, rows: 3), cellSize: 1.2)
        let graph = TorusGraph()
        var monitor = SafetyMonitor(area: area, graph: graph,
                                    start: PlayerState(room: graph.start, cell: GridCell(x: 1, y: 1)))
        let xs = [2.30, 2.35, 2.4, 2.45, 2.5]
        var crossings = 0
        for (index, x) in xs.enumerated() {
            let sample = PoseSample(position: Vec2(x, 1.8), height: 1.4, time: Double(index) / 60, tracking: .normal)
            let output = monitor.update(sample, heading: Vec2(1, 0), peeking: false)
            XCTAssertFalse(output.paused, "x = \(x)")
            if output.crossed != nil { crossings += 1 }
        }
        XCTAssertEqual(crossings, 1)
        XCTAssertEqual(monitor.state.cell, GridCell(x: 2, y: 1))
    }
}

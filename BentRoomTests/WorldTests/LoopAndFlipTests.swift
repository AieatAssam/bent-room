import XCTest
import BentWorld

final class LoopAndFlipTests: XCTestCase {
    private let grid = PlayGrid(columns: 2, rows: 2)
    /// The only cell from which a walk east, north, west, south stays on the 2x2 grid.
    private let loopStart = GridCell(x: 0, y: 0)

    /// Every state reachable from each start cell on the 2x2 grid, with the start pose identity.
    private func reachableStates(in graph: some RoomGraph) -> [PlayerState] {
        grid.cells.flatMap { cell -> [PlayerState] in
            let start = PlayerState(room: graph.start, cell: cell)
            return Array(Reachability.states(from: start, in: graph, grid: grid).keys)
        }
    }

    func testLoopEveryCellHasIdentityPose() {
        let graph = TorusGraph()
        for state in reachableStates(in: graph) {
            XCTAssertEqual(state.pose, .identity, "cell=\(state.cell)")
        }
    }

    func testFlipOneColumnNormalAndOtherMirrored() {
        let graph = KleinGraph()
        let start = PlayerState(room: graph.start, cell: loopStart)
        var mirroredByColumn: [Int: Set<Bool>] = [:]
        for state in Reachability.states(from: start, in: graph, grid: grid).keys {
            mirroredByColumn[state.cell.x, default: []].insert(state.mirrored)
        }
        XCTAssertEqual(mirroredByColumn.count, 2)
        XCTAssertEqual(mirroredByColumn[0], [false], "column 0 should be normal")
        XCTAssertEqual(mirroredByColumn[1], [true], "column 1 should be mirrored")
    }

    func testLoopAndFlipAppearanceDependsOnlyOnCell() {
        let torus = TorusGraph()
        let klein = KleinGraph()
        for graph in [torus, klein] as [any RoomGraph] {
            for cell in grid.cells {
                let start = PlayerState(room: graph.start, cell: cell)
                let reached = Reachability.states(from: start, in: graph, grid: grid)
                let posesByCell = Dictionary(grouping: reached.keys, by: \.cell)
                for (reachedCell, states) in posesByCell {
                    let appearances = Set(states.map { "\($0.room)-\($0.pose)" })
                    XCTAssertEqual(appearances.count, 1,
                                   "start=\(cell) reached=\(reachedCell) has several appearances")
                }
            }
        }
    }

    func testLoopWalkEastNorthWestSouthReturnsToIdenticalState() {
        assertWalkReturns(TorusGraph())
    }

    func testFlipWalkEastNorthWestSouthReturnsToIdenticalState() {
        assertWalkReturns(KleinGraph())
    }

    func testLoopConsistencyLaw() {
        assertConsistencyLaw(TorusGraph())
    }

    func testFlipConsistencyLaw() {
        assertConsistencyLaw(KleinGraph())
    }

    private func assertWalkReturns(_ graph: some RoomGraph) {
        let start = PlayerState(room: graph.start, cell: loopStart)
        var state = start
        for edge in [Edge.east, .north, .west, .south] {
            guard let next = state.crossing(edge, in: graph, grid: grid) else {
                XCTFail("could not walk \(edge) from \(state.cell)")
                return
            }
            state = next
        }
        XCTAssertEqual(state, start)
    }

    private func assertConsistencyLaw(_ graph: some RoomGraph) {
        for room in (0..<graph.roomCount).map(RoomID.init) {
            for edge in Edge.allCases {
                guard let join = graph.neighbour(of: room, through: edge) else { continue }
                let back = graph.returnEdge(for: join, enteredThrough: edge)
                XCTAssertEqual(back, join.transform.inverse.apply(edge.opposite))
                XCTAssertEqual(graph.neighbour(of: join.room, through: back),
                               Join(room: room, transform: join.transform.inverse),
                               "room \(room) edge \(edge)")
            }
        }
    }
}

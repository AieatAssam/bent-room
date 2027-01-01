import XCTest
import BentWorld

final class HyperbolicGraphTests: XCTestCase {
    private let graph = HyperbolicGraph()
    private let grid3 = PlayGrid(columns: 3, rows: 3)

    /// The state of the walker in the start cell (0,0) of the 3x3 grid, facing the start room.
    private func start(at cell: GridCell = GridCell(x: 0, y: 0)) -> PlayerState {
        PlayerState(room: graph.start, cell: cell)
    }

    /// Walks the given physical edges in turn, or returns nil if any door is shut or off the grid.
    private func walk(_ edges: [Edge], from state: PlayerState) -> PlayerState? {
        edges.reduce(state as PlayerState?) { current, edge in
            current?.crossing(edge, in: graph, grid: grid3)
        }
    }

    private var loop: [Edge] { [.east, .north, .west, .south] }

    func testNewRoomsAtDistancesZeroToFourAre1_4_12_28_64() {
        var counts = [Int: Int]()
        for index in 0..<graph.roomCount {
            counts[graph.distance(of: RoomID(index)), default: 0] += 1
        }
        XCTAssertEqual((0...4).map { counts[$0, default: 0] }, [1, 4, 12, 28, 64])
    }

    func testWalkableRoomCountIs109() {
        XCTAssertEqual(graph.roomCount, 109)
    }

    func testWalkableRoomsHaveIndicesInBreadthFirstOrder() {
        var previous = 0
        for index in 0..<graph.roomCount {
            let distance = graph.distance(of: RoomID(index))
            XCTAssertGreaterThanOrEqual(distance, previous, "room \(index)")
            XCTAssertLessThanOrEqual(distance, HyperbolicGraph.defaultOpenRadius)
            previous = distance
        }
    }

    func testDoorsShutBeyondOpenRadiusButBuiltNeighbourSeesThrough() {
        let edgeOfWalkable = (0..<graph.roomCount)
            .map(RoomID.init)
            .first { room in
                Edge.allCases.contains { graph.neighbour(of: room, through: $0) == nil
                    && graph.builtNeighbour(of: room, through: $0) != nil }
            }
        XCTAssertNotNil(edgeOfWalkable, "some walkable room should have a shut door that was built")
        XCTAssertGreaterThan(graph.builtRoomCount, graph.roomCount)
    }

    func testConsistencyLawForEveryWalkableRoomAndOpenEdge() {
        var checked = 0
        for index in 0..<graph.roomCount {
            let room = RoomID(index)
            for edge in Edge.allCases {
                guard let join = graph.neighbour(of: room, through: edge) else { continue }
                let back = graph.returnEdge(for: join, enteredThrough: edge)
                XCTAssertEqual(back, join.transform.inverse.apply(edge.opposite))
                XCTAssertEqual(graph.neighbour(of: join.room, through: back),
                               Join(room: room, transform: join.transform.inverse),
                               "room \(index) edge \(edge)")
                checked += 1
            }
        }
        XCTAssertGreaterThan(checked, 0)
    }

    func testAnyDoorThenStraightBackRestoresStateFromManyStates() {
        var states = 0
        for cell in grid3.cells {
            for reached in Reachability.states(from: start(at: cell), in: graph, grid: grid3).keys {
                states += 1
                for edge in Edge.allCases {
                    guard let through = reached.crossing(edge, in: graph, grid: grid3) else { continue }
                    let back = through.crossing(edge.opposite, in: graph, grid: grid3)
                    XCTAssertEqual(back, reached, "from \(reached) through \(edge)")
                }
            }
        }
        XCTAssertGreaterThan(states, 100)
    }

    func testWalkingEastNorthWestSouthRoundAPillarEndsNextDoorInSameCell() throws {
        let end = try XCTUnwrap(walk(loop, from: start()))
        XCTAssertEqual(end.cell, GridCell(x: 0, y: 0))
        XCTAssertNotEqual(end.room, graph.start)
        XCTAssertTrue(Edge.allCases.contains { graph.neighbour(of: graph.start, through: $0)?.room == end.room },
                      "the room reached should be a direct neighbour of the start room")
    }

    func testWalkingEastNorthWestSouthEastReturnsToStartRoomTurnedAQuarterTurn() throws {
        let end = try XCTUnwrap(walk(loop + [.east], from: start()))
        XCTAssertEqual(end.room, graph.start)
        XCTAssertEqual(end.cell, GridCell(x: 1, y: 0))
        XCTAssertFalse(end.mirrored)
        XCTAssertTrue(end.orientation == 1 || end.orientation == 3,
                      "expected a quarter turn, got \(end.orientation)")
    }

    func testRepeatingTheLoopRestoresRoomAndPoseAfterFiveLoopsOnly() throws {
        let origin = start()
        var state = origin
        var restoredAt: [Int] = []
        for door in 1...20 {
            state = try XCTUnwrap(state.crossing(loop[(door - 1) % 4], in: graph, grid: grid3),
                                  "door \(door) should be open")
            if state.room == origin.room && state.pose == origin.pose {
                restoredAt.append(door)
            }
        }
        XCTAssertEqual(restoredAt, [20])
    }

    func testFewestDoorsFromCentreReachAllRoomsWithinBounds() {
        let centre = PlayerState(room: graph.start, cell: GridCell(x: 1, y: 1))
        let rooms = Reachability.fewestDoors(from: centre, in: graph, grid: grid3)
        XCTAssertEqual(rooms.count, 109)

        var worstByDistance = [Int: Int]()
        for (room, doors) in rooms {
            let distance = graph.distance(of: room)
            worstByDistance[distance] = max(worstByDistance[distance] ?? 0, doors)
        }
        let bounds = [1: 1, 2: 5, 3: 8, 4: 11]
        for (distance, bound) in bounds {
            XCTAssertLessThanOrEqual(worstByDistance[distance] ?? 0, bound,
                                     "fewest doors at distance \(distance)")
        }
    }

    func testBuildIsFast() {
        let clock = ContinuousClock()
        let elapsed = clock.measure { _ = HyperbolicGraph() }
        XCTAssertLessThan(elapsed, .seconds(5))
    }
}

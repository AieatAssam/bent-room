import BentAR
import BentLevels
import BentRender
import BentWorld
import XCTest

final class BentLevelTests: XCTestCase {
    private let graph = HyperbolicGraph()
    private let grid = PlayGrid(columns: 3, rows: 3)
    /// The centre cell's centre, where the pillar circuit starts.
    private let centreCell = Vec2(1.5, 1.5)
    /// The five legs of the circuit round the pillar at (2, 2), each through the doorway midpoint to the next cell's centre.
    private let circuitLegs: [[Vec2]] = [
        [Vec2(2.0, 1.5), Vec2(2.5, 1.5)],
        [Vec2(2.5, 2.0), Vec2(2.5, 2.5)],
        [Vec2(2.0, 2.5), Vec2(1.5, 2.5)],
        [Vec2(1.5, 2.0), Vec2(1.5, 1.5)],
        [Vec2(2.0, 1.5), Vec2(2.5, 1.5)],
    ]

    private func walkCircuit(_ walk: inout TestWalk, legs: Int) {
        for leg in circuitLegs.prefix(legs) {
            walk.walk(through: leg)
        }
    }

    func testFiveDoorsRoundThePillarReturnHomeAndBeginThePart() {
        var walk = TestWalk(level: .bent, area: bentArea, start: centreCell)
        walkCircuit(&walk, legs: 5)
        let objectives = changes(walk.frames.map(\.objective))
        let expected: [Objective] = [0, 1, 2, 3, 4, 5].map { Objective.circlePillar(doors: $0) } + [.findBeacon]
        XCTAssertEqual(objectives, expected)
        XCTAssertEqual(walk.session.state?.room, graph.start)
        XCTAssertEqual(count(.success, in: walk.frames), 1)
        XCTAssertEqual(doorCounts(in: walk.frames), [1, 2, 3, 4, 5])
    }

    func testChalkCountsTheDoorsWithTheRightMarks() {
        for n in 1...5 {
            var walk = TestWalk(level: .bent, area: bentArea, start: centreCell)
            walkCircuit(&walk, legs: n)
            // One mark per door walked, and each mark carries its own count.
            let marks = (1...5).filter { count in
                prop(PropKeys.chalk(count), in: walk.frames.last!) != nil
            }
            XCTAssertEqual(marks, Array(1...n), "after \(n) doors")
        }
    }

    func testBrokenCircuitRestartsTheCount() {
        var walk = TestWalk(level: .bent, area: bentArea, start: Vec2(0.5, 0.5))
        walk.walk(through: [Vec2(1.0, 0.5), Vec2(1.5, 0.5)])
        walk.walk(through: [Vec2(1.5, 1.0), Vec2(1.5, 1.5)])
        XCTAssertEqual(walk.frames.last?.objective, .circlePillar(doors: 2))
        walk.walk(through: [Vec2(2.0, 1.5), Vec2(2.5, 1.5)])
        XCTAssertEqual(walk.frames.last?.objective, .circlePillar(doors: 1))
        XCTAssertNotNil(prop(PropKeys.chalk(1), in: walk.frames.last!))
        XCTAssertNil(prop(PropKeys.chalk(2), in: walk.frames.last!), "a new circuit clears the old chalk")
    }

    func testFourTurnsRoundThePillarAreNotHome() {
        var walk = TestWalk(level: .bent, area: bentArea, start: centreCell)
        walkCircuit(&walk, legs: 4)
        XCTAssertEqual(walk.frames.last?.message, .fourTurnsNotHome)
        XCTAssertNotEqual(walk.session.state?.room, graph.start)
        XCTAssertEqual(walk.frames.last?.objective, .circlePillar(doors: 4))
        XCTAssertEqual(showings(of: .fourTurnsNotHome, in: walk.frames), 1)
    }

    func testCircuitOfFiveDoorsReturnsToTheStartRoomFromEveryRoomWithOpenDoors() throws {
        // From a room two doorways from the start, every room of the circuit is within four doorways, so every door is open.
        var checked = 0
        for index in 0..<graph.roomCount where graph.distance(of: RoomID(index)) <= 2 {
            var state = PlayerState(room: RoomID(index), cell: GridCell(x: 1, y: 1))
            for edge in [Edge.east, .north, .west, .south, .east] {
                state = try XCTUnwrap(state.crossing(edge, in: graph, grid: grid))
            }
            XCTAssertEqual(state.room, RoomID(index))
            checked += 1
        }
        XCTAssertEqual(checked, 1 + 4 + 12)
    }

    func testBeaconIsThreeRoomsAway() throws {
        var walk = TestWalk(level: .bent, area: bentArea, start: centreCell)
        walkCircuit(&walk, legs: 5)
        let beacon = try XCTUnwrap(prop(PropKeys.beacon, in: walk.frames.last!))
        XCTAssertEqual(graph.distance(of: beacon.room), 3)
    }

    func testThreadHasOnePieceForEachRoomOnTheRoute() {
        var walk = TestWalk(level: .bent, area: bentArea, start: centreCell)
        XCTAssertEqual(threadCount(walk.frames[0]), 1)
        walkCircuit(&walk, legs: 5)
        XCTAssertEqual(threadCount(walk.frames.last!), 6, "the start room, then one room per door")
    }

    func testThreadRewindsWhenThePlayerDoublesBack() {
        var walk = TestWalk(level: .bent, area: bentArea, start: centreCell)
        walk.walk(through: [Vec2(2.0, 1.5), Vec2(2.5, 1.5)])
        XCTAssertEqual(threadCount(walk.frames.last!), 2)
        walk.walk(through: [Vec2(2.0, 1.5), centreCell])
        XCTAssertEqual(threadCount(walk.frames.last!), 1)
        XCTAssertEqual(walk.session.state?.room, graph.start)
    }

    func testCompassPointsAlongAShortestRoute() throws {
        let script = ScriptedPlayer.script(for: .bent, area: bentArea)
        let frames = ScriptRunner.run(script, level: .bent, area: bentArea)
        let index = try XCTUnwrap(frames.firstIndex { $0.compass != nil })
        let frame = frames[index]
        let state = frame.safety.state
        let compass = try XCTUnwrap(frame.compass)
        let position = script[index].position
        let goalRoom = try XCTUnwrap(prop(PropKeys.beacon, in: frame)).room
        let goal: (PlayerState) -> Bool = { $0.room == goalRoom }
        let route = try XCTUnwrap(RoutePlanner.route(from: state, in: graph, grid: grid, to: goal))

        // The doorway that the compass points most nearly at.
        let aimed = Edge.allCases.map { edge -> (edge: Edge, alignment: Double) in
            let doorway = bentArea.centre(of: state.cell) + bentArea.layout.doorwayCentre(edge) - position
            return (edge, doorway.dot(compass) / doorway.length)
        }
        let best = try XCTUnwrap(aimed.max { $0.alignment < $1.alignment })
        XCTAssertGreaterThan(best.alignment, 0.999)
        XCTAssertEqual(best.edge, route.first)

        // Walking that doorway makes the route one door shorter.
        let next = try XCTUnwrap(state.crossing(best.edge, in: graph, grid: grid))
        XCTAssertEqual(RoutePlanner.route(from: next, in: graph, grid: grid, to: goal)?.count, route.count - 1)
    }

    func testCompassIsNilInPartAAndWhenTheHintIsOff() {
        let script = ScriptedPlayer.script(for: .bent, area: bentArea)
        let frames = ScriptRunner.run(script, level: .bent, area: bentArea)
        XCTAssertTrue(frames.filter { isCirclePillar($0.objective) }.allSatisfy { $0.compass == nil })

        let quiet = script.map { step -> ScriptedStep in
            var step = step
            step.actions = []
            return step
        }
        let unhinted = ScriptRunner.run(quiet, level: .bent, area: bentArea)
        XCTAssertTrue(unhinted.allSatisfy { $0.compass == nil })
    }
}

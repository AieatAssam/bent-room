import BentAR
import BentLevels
import BentRender
import BentWorld
import XCTest

/// The bent level's rooms, built once for the whole file: building them takes a while.
private let bentGraph = HyperbolicGraph()

final class BentLevelTests: XCTestCase {
    private let graph = bentGraph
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

    func testFiveDoorsHomeIsSaidForAFewSeconds() {
        var walk = TestWalk(level: .bent, area: bentArea, start: centreCell)
        walkCircuit(&walk, legs: 5)
        XCTAssertEqual(walk.frames.last?.message, .fiveDoorsHome)
        XCTAssertEqual(walk.frames.last?.objective, .findBeacon)
        for _ in 0..<(4 * 60) {
            walk.send()
        }
        XCTAssertNil(walk.frames.last?.message, "the message goes after a few seconds")
        XCTAssertEqual(showings(of: .fiveDoorsHome, in: walk.frames), 1)
    }

    func testAWrongTurnAfterTwoDoorsCountsAgainAndSaysSo() {
        var walk = TestWalk(level: .bent, area: bentArea, start: centreCell)
        // Anticlockwise round the pillar at (1, 1): west, then south. Then back north, which is no turn round it.
        walk.walk(through: [Vec2(1.0, 1.5), Vec2(0.5, 1.5)])
        walk.walk(through: [Vec2(0.5, 1.0), Vec2(0.5, 0.5)])
        XCTAssertEqual(walk.frames.last?.objective, .circlePillar(doors: 2))
        walk.walk(through: [Vec2(0.5, 1.0), Vec2(0.5, 1.5)])
        XCTAssertEqual(walk.frames.last?.objective, .circlePillar(doors: 1))
        XCTAssertEqual(walk.frames.last?.message, .differentPillar)
        XCTAssertEqual(showings(of: .differentPillar, in: walk.frames), 1)
    }

    func testAWrongTurnAfterOneDoorDoesNotSayDifferentPillar() {
        var walk = TestWalk(level: .bent, area: bentArea, start: centreCell)
        walk.walk(through: [Vec2(1.0, 1.5), Vec2(0.5, 1.5)])
        walk.walk(through: [Vec2(1.0, 1.5), Vec2(1.5, 1.5)])
        XCTAssertEqual(walk.frames.last?.objective, .circlePillar(doors: 1))
        XCTAssertEqual(showings(of: .differentPillar, in: walk.frames), 0)
    }

    func testARingMarksThePillarInEachOfTheFiveRoomsAtItsCorner() {
        let walk = TestWalk(level: .bent, area: bentArea, start: centreCell)
        let rings = walk.frames[0].props.filter { $0.mesh == PropKeys.pillarRing }
        XCTAssertEqual(rings.count, 5)
        XCTAssertEqual(Set(rings.map(\.room)).count, 5, "five different rooms")
        // The pillar is the south-west corner of the centre cell, at (1, 1). Every room's ring is on a corner of the room.
        for ring in rings {
            let x = abs(Double(ring.transform.columns[3].x))
            let z = abs(Double(ring.transform.columns[3].z))
            XCTAssertEqual(x, 0.5, accuracy: 1e-5)
            XCTAssertEqual(z, 0.5, accuracy: 1e-5)
        }
    }

    func testTheRingsStayAtThePillarWhicheverWayRoundThePlayerWalks() {
        let anticlockwise = ringedCircuit(clockwise: false)
        let clockwise = ringedCircuit(clockwise: true)
        for legs in [anticlockwise, clockwise] {
            var walk = TestWalk(level: .bent, area: bentArea, start: centreCell)
            let rings = walk.frames[0].props.filter { $0.mesh == PropKeys.pillarRing }
            for leg in legs {
                walk.walk(through: leg)
            }
            for frame in walk.frames {
                let state = frame.safety.state
                guard let ring = rings.first(where: { $0.room == state.room }) else {
                    return XCTFail("room \(state.room.index) has no ring")
                }
                let expected = state.pose.inverse.apply(Vec2(1, 1) - bentArea.centre(of: state.cell))
                XCTAssertEqual(Double(ring.transform.columns[3].x), expected.x, accuracy: 1e-5)
                XCTAssertEqual(Double(-ring.transform.columns[3].z), expected.y, accuracy: 1e-5)
            }
        }
    }

    func testFollowingTheCompassFromTheStartFinishesTheCircuitInFiveDoors() throws {
        var walk = TestWalk(level: .bent, area: bentArea, start: centreCell)
        walk.act(.toggleHint)
        XCTAssertTrue(walk.frames.last!.hintOn)
        for _ in 0..<5 {
            takeCompassDoor(&walk)
        }
        XCTAssertEqual(doorCounts(in: walk.frames), [1, 2, 3, 4, 5])
        XCTAssertEqual(walk.frames.last?.objective, .findBeacon)
    }

    func testFollowingTheCompassAfterAFirstDoorInEitherDirectionFinishesTheCircuitInFiveDoors() throws {
        // The rings mark the pillar at (1, 1), the centre cell's south-west corner. Its two doors from the
        // start are west and south: the first leg of each circuit.
        for clockwise in [false, true] {
            var walk = TestWalk(level: .bent, area: bentArea, start: centreCell)
            walk.act(.toggleHint)
            walk.walk(through: ringedCircuit(clockwise: clockwise)[0])
            XCTAssertEqual(walk.frames.last?.objective, .circlePillar(doors: 1), "clockwise: \(clockwise)")
            for _ in 0..<4 {
                takeCompassDoor(&walk)
            }
            XCTAssertEqual(doorCounts(in: walk.frames), [1, 2, 3, 4, 5], "clockwise: \(clockwise)")
            XCTAssertEqual(walk.frames.last?.objective, .findBeacon, "clockwise: \(clockwise)")
        }
    }

    func testEveryOpenRoomHasRoomsThreeDoorwaysAwayToChooseFrom() {
        for index in 0..<bentGraph.roomCount {
            let distances = bentGraph.roomDistances(from: RoomID(index))
            let candidates = distances.values.filter { $0 == 3 }.count
            XCTAssertGreaterThanOrEqual(candidates, 5, "room \(index)")
        }
    }

    func testBeaconIsThreeRoomsAway() throws {
        var walk = TestWalk(level: .bent, area: bentArea, start: centreCell)
        walkCircuit(&walk, legs: 5)
        let beacon = try XCTUnwrap(prop(PropKeys.beacon, in: walk.frames.last!))
        XCTAssertEqual(graph.distance(of: beacon.room), 3)
    }

    func testThreadHasOnePieceForEachRoomOnTheRoute() throws {
        var walk = TestWalk(level: .bent, area: bentArea, start: centreCell)
        XCTAssertEqual(threadCount(walk.frames[0]), 1)
        walkCircuit(&walk, legs: 5)
        let fifthDoor = try XCTUnwrap(walk.frames.last { $0.objective == .circlePillar(doors: 5) })
        XCTAssertEqual(threadCount(fifthDoor), 6, "the start room, then one room per door")
        XCTAssertEqual(threadCount(walk.frames.last!), 1, "once the circuit closes, the thread starts again from home")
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

    /// Level 3 from random starts: the walk wanders through a few doors, then circles a pillar of its cell.
    /// Home is the room the closing circuit began in, and the beacon is three doorways from it, never in the
    /// room the player is in. The compass is checked on the way to the beacon and back home.
    func testHomeAndBeaconAreSetByTheCircuitWhereverTheWanderingLeft() throws {
        var closed = 0
        var homeWasNotTheStart = 0
        for seed in 0..<400 {
            var random = SeededRandom(seed: UInt64(seed))
            var walk = TestWalk(level: .bent, area: bentArea, start: centreCell)
            for _ in 0..<Int.random(in: 0...6, using: &random) {
                let state = walk.session.state!
                let open = Edge.allCases.filter { state.crossing($0, in: graph, grid: grid) != nil }
                walkRoute(&walk, [try XCTUnwrap(open.randomElement(using: &random))])
            }
            guard let legs = openCircuit(from: walk.session.state!, random: &random) else { continue }
            for edge in legs where !walk.frames.contains(where: { $0.objective == .findBeacon }) {
                walkRoute(&walk, [edge])
            }
            guard let closing = walk.frames.firstIndex(where: { $0.objective == .findBeacon }) else { continue }
            closed += 1
            let circuitHome = homeOfClosingCircuit(walk.frames, closingAt: closing)
            if circuitHome != graph.start { homeWasNotTheStart += 1 }

            XCTAssertEqual(walk.session.homeRoom, circuitHome, "seed \(seed): home is where the circuit began")
            let beacon = try XCTUnwrap(prop(PropKeys.beacon, in: walk.frames.last!)).room
            XCTAssertEqual(bentGraph.roomDistances(from: circuitHome)[beacon], 3, "seed \(seed)")
            for frame in walk.frames where prop(PropKeys.beacon, in: frame) != nil {
                XCTAssertNotEqual(frame.safety.state.room, beacon, "seed \(seed): the beacon is never in the room the player is in")
            }

            walk.act(.toggleHint)
            assertCompass(walk, pointsTo: { $0.room == beacon })
            let beaconRoute = try XCTUnwrap(RoutePlanner.route(from: walk.session.state!, in: graph, grid: grid,
                                                               to: { $0.room == beacon }))
            walkRoute(&walk, beaconRoute)
            XCTAssertEqual(walk.frames.last?.objective, .returnHome, "seed \(seed)")
            assertCompass(walk, pointsTo: { $0.room == circuitHome })
            let homeRoute = try XCTUnwrap(RoutePlanner.route(from: walk.session.state!, in: graph, grid: grid,
                                                             to: { $0.room == circuitHome }))
            walkRoute(&walk, homeRoute)
            XCTAssertEqual(walk.frames.last?.completed, true, "seed \(seed): home ends the level")
        }
        XCTAssertGreaterThan(closed, 100, "enough walks closed the circuit to mean something")
        XCTAssertGreaterThan(homeWasNotTheStart, 50, "many circuits began away from the start room")
    }

    func testCompassIsNilWhenTheHintIsOff() {
        let script = ScriptedPlayer.script(for: .bent, area: bentArea)
        let quiet = script.map { step -> ScriptedStep in
            var step = step
            step.actions = []
            return step
        }
        let unhinted = ScriptRunner.run(quiet, level: .bent, area: bentArea)
        XCTAssertTrue(unhinted.allSatisfy { $0.compass == nil })
    }
}

/// The five legs of an anticlockwise or clockwise circuit round the pillar at (1, 1), which is the south-west
/// corner of the centre cell. Each leg goes through a doorway and on to the next cell's centre.
private func ringedCircuit(clockwise: Bool) -> [[Vec2]] {
    let anticlockwise: [[Vec2]] = [
        [Vec2(1.0, 1.5), Vec2(0.5, 1.5)],
        [Vec2(0.5, 1.0), Vec2(0.5, 0.5)],
        [Vec2(1.0, 0.5), Vec2(1.5, 0.5)],
        [Vec2(1.5, 1.0), Vec2(1.5, 1.5)],
        [Vec2(1.0, 1.5), Vec2(0.5, 1.5)],
    ]
    let clockwiseLegs: [[Vec2]] = [
        [Vec2(1.5, 1.0), Vec2(1.5, 0.5)],
        [Vec2(1.0, 0.5), Vec2(0.5, 0.5)],
        [Vec2(0.5, 1.0), Vec2(0.5, 1.5)],
        [Vec2(1.0, 1.5), Vec2(1.5, 1.5)],
        [Vec2(1.5, 1.0), Vec2(1.5, 0.5)],
    ]
    return clockwise ? clockwiseLegs : anticlockwise
}

/// The compass should point along the first doorway of the shortest route to the goal.
/// Walks through the doorway the compass points at from the walk's last frame, and into the next cell.
private func takeCompassDoor(_ walk: inout TestWalk) {
    let frame = walk.frames.last!
    guard let compass = frame.compass else {
        XCTFail("the hint shows no arrow")
        return
    }
    let cell = frame.safety.state.cell
    let edge = Edge.allCases.max { a, b in
        let doorwayA = bentArea.centre(of: cell) + bentArea.layout.doorwayCentre(a) - walk.position
        let doorwayB = bentArea.centre(of: cell) + bentArea.layout.doorwayCentre(b) - walk.position
        return doorwayA.dot(compass) / doorwayA.length < doorwayB.dot(compass) / doorwayB.length
    }!
    let doorway = bentArea.centre(of: cell) + bentArea.layout.doorwayCentre(edge)
    XCTAssertGreaterThan(((doorway - walk.position) * (1 / (doorway - walk.position).length)).dot(compass), 0.999)
    walk.walk(through: [doorway, bentArea.centre(of: cell.stepped(edge))])
}

private func assertCompass(_ walk: TestWalk, pointsTo goal: (PlayerState) -> Bool,
                           file: StaticString = #filePath, line: UInt = #line) {
    let frame = walk.frames.last!
    let state = frame.safety.state
    let route = RoutePlanner.route(from: state, in: bentGraph, grid: bentArea.grid, to: goal)!
    guard let first = route.first else {
        XCTAssertNil(frame.compass, file: file, line: line)
        return
    }
    // Walking straight along the arrow passes through the opening of the first doorway.
    guard let compass = frame.compass else { return XCTFail("no arrow", file: file, line: line) }
    let doorway = bentArea.centre(of: state.cell) + bentArea.layout.doorwayCentre(first) - walk.position
    let ahead = compass.dot(first.direction)
    XCTAssertGreaterThan(ahead, 0, file: file, line: line)
    let crossing = compass * (doorway.dot(first.direction) / ahead)
    XCTAssertLessThan((crossing - doorway).length, bentArea.layout.halfDoorway, file: file, line: line)
}

/// A small seeded generator, so that the random walks are the same on every run.
private struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// The room the closing circuit began in: the room before the first of the five doors walked up to the
/// closing frame. A door is a frame in which the cell changes.
private func homeOfClosingCircuit(_ frames: [GameFrame], closingAt index: Int) -> RoomID {
    var roomsBeforeDoors: [RoomID] = []
    for i in 1...index where frames[i].safety.state.cell != frames[i - 1].safety.state.cell {
        roomsBeforeDoors.append(frames[i - 1].safety.state.room)
    }
    return roomsBeforeDoors[roomsBeforeDoors.count - 5]
}

/// The doors of a five-door circuit round one pillar of the state's cell, in a random order of the four
/// corners, or nil if no corner of the cell has a circuit that the doors allow.
private func openCircuit(from state: PlayerState, random: inout SeededRandom) -> [Edge]? {
    let grid = PlayGrid(columns: 3, rows: 3)
    let graph = bentGraph
    for quadrant in [0, 1, 2, 3].shuffled(using: &random) {
        // Quadrant q starts with the edge q quarter turns anticlockwise from east, and each door turns on a quarter.
        let edges = (0..<5).map { Edge(rawValue: (quadrant + $0) % 4)! }
        var walked = state
        var legal = true
        for edge in edges {
            guard let next = walked.crossing(edge, in: graph, grid: grid) else {
                legal = false
                break
            }
            walked = next
        }
        if legal { return edges }
    }
    return nil
}

/// Walks through the physical doorways `edges`, from the cell the walk is in, through each cell's centre.
private func walkRoute(_ walk: inout TestWalk, _ edges: [Edge]) {
    var cell = walk.session.state!.cell
    var points: [Vec2] = []
    for edge in edges {
        points.append(bentArea.centre(of: cell) + bentArea.layout.doorwayCentre(edge))
        cell = cell.stepped(edge)
        points.append(bentArea.centre(of: cell))
    }
    walk.walk(through: points)
}

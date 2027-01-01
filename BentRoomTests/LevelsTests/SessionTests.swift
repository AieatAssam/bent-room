import BentAR
import BentLevels
import BentRender
import BentWorld
import XCTest

final class SessionTests: XCTestCase {
    func testNothingStartsUntilTheCameraIsOnOpenFloorInsideTheArea() throws {
        var session = GameSession(level: .loop, area: twoByTwo, mode: .story)
        var time = 0.0
        /// One sample at `position`, with the next time step.
        func update(_ position: Vec2, tracking: TrackingQuality = .normal) -> GameFrame {
            time += 1 / 60
            return session.update(sample: PoseSample(position: position, height: TestWalk.height, time: time,
                                                     tracking: tracking),
                                  heading: Vec2(1, 0), peeking: false, actions: [.primary])
        }

        // The camera is outside the area when tracking is lost, and it comes back there.
        let limited = update(Vec2(-0.5, 0.5), tracking: .lost(.limited))
        XCTAssertTrue(limited.safety.paused)
        XCTAssertEqual(limited.safety.notice, .trackingLost(.limited))
        XCTAssertEqual(limited.safety.cameraBlend, 1)
        XCTAssertNil(session.state)

        // Tracking returns. The walk waits for the hold before anything can start: the returning sample and the
        // 59 after it are all inside the second.
        for _ in 0..<60 {
            let held = update(Vec2(-0.5, 0.5))
            XCTAssertTrue(held.safety.paused)
            XCTAssertNil(session.state)
        }

        // Once the hold is over, the camera is still outside the area, so nothing starts.
        let outside = update(Vec2(-0.5, 0.5))
        XCTAssertEqual(outside.safety.notice, .outsidePlayArea)
        XCTAssertTrue(outside.safety.paused)
        XCTAssertNil(session.state)

        // (0.02, 0.02) is inside cell (0, 0), but inside the pillar at the corner.
        var pillar: GameFrame?
        for position in WalkPath.steps(from: Vec2(-0.5, 0.5), to: Vec2(0.02, 0.02)) {
            pillar = update(position)
        }
        XCTAssertEqual(pillar?.safety.notice, .returnToCell(GridCell(x: 0, y: 0)))
        XCTAssertNil(session.state)

        var started: GameFrame?
        for position in WalkPath.steps(from: Vec2(0.02, 0.02), to: Vec2(0.6, 0.6)) {
            started = update(position)
        }
        XCTAssertFalse(try XCTUnwrap(started).safety.paused)
        XCTAssertEqual(session.state, PlayerState(room: RoomID(0), cell: GridCell(x: 0, y: 0)))
    }

    func testASessionFedTheMiddleOfTheNearEdgeNeverStarts() {
        // The line between the two columns of the 2 by 2 grid, from the near edge to the far one, with 1 cm of sway.
        var session = GameSession(level: .loop, area: twoByTwo, mode: .story)
        let side = twoByTwo.width
        var time = 0.0
        for step in 0...240 {
            time += 1 / 60
            let sway = step % 2 == 0 ? 0.01 : -0.01
            let position = Vec2(side / 2 + sway, side * Double(step) / 240)
            _ = session.update(sample: PoseSample(position: position, height: TestWalk.height, time: time,
                                                  tracking: .normal),
                               heading: Vec2(1, 0), peeking: false, actions: [.primary])
            XCTAssertNil(session.state, "sample \(step) at \(position)")
        }
    }

    func testASessionStartsWhenTheCameraIsInTheMiddleOfACell() {
        var session = GameSession(level: .loop, area: twoByTwo, mode: .story)
        _ = session.update(sample: PoseSample(position: Vec2(0.6, 0.6), height: TestWalk.height, time: 0,
                                              tracking: .normal),
                           heading: Vec2(1, 0), peeking: false, actions: [])
        XCTAssertEqual(session.state, PlayerState(room: RoomID(0), cell: GridCell(x: 0, y: 0)))
    }

    func testAStandingPlayerStartsOnlyAboveAQuarterMetreInsideACellsEdge() {
        // The middle of cell (0, 0) is (0.6, 0.6), and its east edge is at 1.2 m. Standing 0.24 m inside that edge
        // does not start the level, and 0.26 m does.
        var session = GameSession(level: .loop, area: twoByTwo, mode: .story)
        var time = 0.0
        func update(_ x: Double) {
            time += 1 / 60
            _ = session.update(sample: PoseSample(position: Vec2(x, 0.6), height: TestWalk.height, time: time,
                                                  tracking: .normal),
                               heading: Vec2(1, 0), peeking: false, actions: [])
        }
        for _ in 0..<60 {
            update(1.2 - 0.24)
        }
        XCTAssertNil(session.state, "0.24 m inside the edge is not far enough in")
        update(1.2 - 0.26)
        XCTAssertEqual(session.state, PlayerState(room: RoomID(0), cell: GridCell(x: 0, y: 0)))
    }

    func testAJumpFromOutsideIntoTheGridAtTheStartLatchesWithNoLevelStarted() {
        // The phone was outside the grid when the setup ended, so the carried sample is outside.
        var session = GameSession(level: .loop, area: twoByTwo, mode: .story,
                                  carrying: PositionTrust(carrying: PoseSample(position: Vec2(-0.9, 0.6), height: 1.4,
                                                                              time: 0, tracking: .normal)))
        // 1.7 m in one frame, onto the grid.
        let frame = session.update(sample: PoseSample(position: Vec2(0.8, 0.6), height: 1.4, time: 1 / 60,
                                                      tracking: .normal),
                                   heading: Vec2(1, 0), peeking: false, actions: [])
        XCTAssertEqual(frame.safety.notice, .checkSpace)
        XCTAssertTrue(frame.safety.paused)
        XCTAssertNil(session.state)
        XCTAssertTrue(session.needsRecheck)
    }

    func testTheSessionStartsOnlyAfterTheSpaceIsConfirmed() {
        var session = GameSession(level: .loop, area: twoByTwo, mode: .story,
                                  carrying: PositionTrust(carrying: PoseSample(position: Vec2(-0.9, 0.6), height: 1.4,
                                                                              time: 0, tracking: .normal)))
        _ = session.update(sample: PoseSample(position: Vec2(0.8, 0.6), height: 1.4, time: 1 / 60, tracking: .normal),
                           heading: Vec2(1, 0), peeking: false, actions: [])
        session.confirmSpace()
        let frame = session.update(sample: PoseSample(position: Vec2(0.8, 0.6), height: 1.4, time: 2 / 60,
                                                      tracking: .normal),
                                   heading: Vec2(1, 0), peeking: false, actions: [])
        XCTAssertFalse(frame.safety.paused)
        XCTAssertEqual(session.state, PlayerState(room: RoomID(0), cell: GridCell(x: 0, y: 0)))
    }

    func testAWalkThroughADoorwayDuringTheHoldIsNotCounted() {
        var walk = TestWalk(level: .loop, area: twoByTwo, start: Vec2(0.6, 0.6))
        walk.send(tracking: .lost(.limited))
        // Tracking returns and the player walks through the east doorway inside the second.
        walk.walk(through: [Vec2(1.8, 0.6)])
        XCTAssertEqual(doorCounts(in: walk.frames), [], "no doorway is counted while the walk waits")
        // Samples 2 to 61 are inside the hold, which starts when tracking returns on sample 2.
        XCTAssertTrue(walk.frames[2..<62].allSatisfy { $0.safety.paused })
        XCTAssertTrue(walk.frames[2..<62].allSatisfy { $0.objective == .putDownLantern })
    }

    func testActionsWhilePausedAreIgnored() {
        var walk = TestWalk(level: .loop, area: twoByTwo, start: Vec2(0.6, 0.6))
        let limited = walk.send(tracking: .lost(.limited), actions: [.primary])
        XCTAssertTrue(limited.safety.paused)
        XCTAssertEqual(limited.objective, .putDownLantern)
        XCTAssertNil(prop(PropKeys.lantern, in: limited))
        XCTAssertFalse(limited.canAct)
        let resumed = walk.send()
        XCTAssertNil(prop(PropKeys.lantern, in: resumed))
        XCTAssertEqual(resumed.objective, .putDownLantern)
    }

    func testActionsOutsideThePlayAreaAreIgnored() {
        var walk = TestWalk(level: .loop, area: twoByTwo, start: Vec2(0.6, 0.6))
        // Out through the west doorway, which has a railing: the player is now outside.
        walk.walk(through: [Vec2(-0.2, 0.6)])
        let outside = walk.send(actions: [.primary])
        XCTAssertEqual(outside.safety.notice, .outsidePlayArea)
        XCTAssertFalse(outside.canAct)
        XCTAssertEqual(outside.objective, .putDownLantern)
        XCTAssertNil(prop(PropKeys.lantern, in: outside))
    }

    func testFootstepsFollowTheDistanceWalked() {
        let area = PlayArea(grid: PlayGrid(columns: 6, rows: 1), cellSize: 1.2)
        var walk = TestWalk(level: .loop, area: area, start: Vec2(0.6, 0.6))
        // 6.0 m at 0.65 m a stride is nine full strides.
        walk.walk(through: [Vec2(6.6, 0.6)])
        XCTAssertEqual(count(.footstep, in: walk.frames), 9)
        XCTAssertEqual(doorCounts(in: walk.frames), [1, 2, 3, 4, 5])
    }

    func testPillarNoteSoundsOncePerApproach() {
        var walk = TestWalk(level: .loop, area: twoByTwo, start: Vec2(0.6, 0.6))
        // The pillar at (1.2, 1.2) is within 0.45 m of (0.9, 0.9) but not of (0.6, 0.6).
        walk.walk(through: [Vec2(0.9, 0.9), Vec2(0.6, 0.6), Vec2(0.9, 0.9), Vec2(0.9, 0.9)])
        XCTAssertEqual(count(.pillar, in: walk.frames), 2)
    }

    func testFigureFacesTheWayThePlayerFacesInAMirroredRoom() throws {
        // The flip level's east door mirrors the room, so the player stands in a mirrored cell.
        var walk = TestWalk(level: .flip, area: twoByTwo, start: Vec2(0.6, 0.6))
        walk.walk(through: [Vec2(1.2, 0.6), Vec2(1.8, 0.6)])
        walk.heading = Vec2(0, 1)
        let frame = walk.send()
        let state = frame.safety.state
        XCTAssertTrue(state.mirrored)
        let figure = try XCTUnwrap(prop(PropKeys.figure, in: frame))
        XCTAssertEqual(figure.shown, .notInEyeRoom)
        XCTAssertEqual(figure.room, state.room)

        // Position: the player's place in the room, from the play area through the pose.
        let inRoom = state.pose.inverse.apply(walk.position - twoByTwo.centre(of: state.cell))
        XCTAssertEqual(figure.transform.columns[3].x, Float(inRoom.x), accuracy: 1e-5)
        XCTAssertEqual(figure.transform.columns[3].z, Float(-inRoom.y), accuracy: 1e-5)

        // Facing north in the play area. In the room the mirror turns north into south: (0, -1).
        // Through the figure's transform, plan east (1, 0) points along the figure's facing.
        let facing = figure.transform * SIMD4<Float>(1, 0, 0, 0)
        let facingInRoom = Vec2(Double(facing.x), Double(-facing.z))
        XCTAssertEqual(facingInRoom.x, 0, accuracy: 1e-5)
        XCTAssertEqual(facingInRoom.y, -1, accuracy: 1e-5)
        // The mirrored cell maps that back to north on the floor, which is where the player is facing.
        let facingOnFloor = state.pose.apply(facingInRoom)
        XCTAssertEqual(facingOnFloor.x, 0, accuracy: 1e-5)
        XCTAssertEqual(facingOnFloor.y, 1, accuracy: 1e-5)
    }

    func testFigureIsPresentOnEveryFrameOfStoryAndWander() {
        var walk = TestWalk(level: .loop, area: twoByTwo, mode: .wander, start: Vec2(0.6, 0.6))
        walk.walk(through: [Vec2(1.8, 0.6), Vec2(0.6, 0.6)])
        walk.act(.primary)
        XCTAssertTrue(walk.frames.allSatisfy { prop(PropKeys.figure, in: $0) != nil })
        XCTAssertTrue(walk.frames.allSatisfy { $0.props.count == 1 }, "wandering draws the figure only")
        XCTAssertFalse(walk.frames.contains { $0.completed })
        XCTAssertTrue(walk.frames.allSatisfy { $0.objective == .wander })
    }

    func testWanderingNeverCompletesOnTheBentRoute() {
        var walk = TestWalk(level: .bent, area: bentArea, mode: .wander, start: Vec2(1.5, 1.5))
        walk.walk(through: [Vec2(2.0, 1.5), Vec2(2.5, 1.5), Vec2(2.5, 2.0), Vec2(2.5, 2.5), Vec2(2.0, 2.5),
                            Vec2(1.5, 2.5), Vec2(1.5, 2.0), Vec2(1.5, 1.5)])
        XCTAssertFalse(walk.frames.contains { $0.completed })
        XCTAssertTrue(walk.frames.allSatisfy { $0.objective == .wander })
        XCTAssertTrue(walk.frames.allSatisfy { threadCount($0) == 0 })
    }

    func testMirrorHandsStaysFlippedWhileStill() {
        var hands = MirrorHands()
        XCTAssertFalse(hands.flipped)
        XCTAssertFalse(hands.update(position: Vec2(0, 0)), "not flipped before it starts")
        hands.start(at: Vec2(0, 0))
        XCTAssertTrue(hands.flipped)
        XCTAssertTrue(hands.update(position: Vec2(0.2, 0.2)), "0.28 m is within 0.3 m")
        XCTAssertFalse(hands.update(position: Vec2(0.4, 0)), "0.4 m is beyond 0.3 m")
        XCTAssertFalse(hands.update(position: Vec2(0, 0)), "it stays dropped")
        hands.start(at: Vec2(0, 0))
        XCTAssertTrue(hands.update(position: Vec2(0, 0.1)), "restarting flips it again")
        hands.stop()
        XCTAssertFalse(hands.flipped)
    }

    func testRoutePlannerFindsTheFewestDoorsAndWalksThere() {
        let graph = HyperbolicGraph()
        let grid = PlayGrid(columns: 3, rows: 3)
        let start = PlayerState(room: graph.start, cell: GridCell(x: 1, y: 1))
        let doors = Reachability.fewestDoors(from: start, in: graph, grid: grid)
        for index in 0..<20 {
            let room = RoomID(index)
            guard let route = RoutePlanner.route(from: start, in: graph, grid: grid, to: { $0.room == room }) else {
                return XCTFail("room \(index) should be reachable")
            }
            XCTAssertEqual(route.count, doors[room], "room \(index)")
            var state = start
            for edge in route {
                state = state.crossing(edge, in: graph, grid: grid)!
            }
            XCTAssertEqual(state.room, room)
        }
        XCTAssertEqual(RoutePlanner.route(from: start, in: graph, grid: grid, to: { _ in true }), [])
        XCTAssertNil(RoutePlanner.route(from: start, in: graph, grid: grid, to: { _ in false }))
    }
}

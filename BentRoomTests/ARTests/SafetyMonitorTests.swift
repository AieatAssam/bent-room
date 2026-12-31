import BentAR
import BentWorld
import XCTest

/// Every test uses cells 2 m square, so the centre of cell (x, y) is (2x + 1, 2y + 1)
/// and the doorway between two neighbours is at the midpoint of their shared side.
final class SafetyMonitorTests: XCTestCase {
    private let threeByThree = PlayGrid(columns: 3, rows: 3)

    private func driver(_ graph: any RoomGraph, columns: Int = 3, rows: Int = 3,
                        start: GridCell) -> WalkDriver {
        let area = PlayArea(grid: PlayGrid(columns: columns, rows: rows), cellSize: 2.0)
        return WalkDriver(monitor: SafetyMonitor(area: area, graph: graph,
                                                 start: PlayerState(room: graph.start, cell: start)))
    }

    // MARK: Boundary fade

    func testBoundaryFadeIsZeroInTheMiddleAndRisesLinearlyToOneAtTheEdge() {
        let walk = [Vec2(1, 3), Vec2(0, 3)]
        var driver = driver(TorusGraph(), start: GridCell(x: 0, y: 1))
        let outputs = driver.walk(through: walk, speed: 0.8)
        let positions = WalkDriver.positions(through: walk, speed: 0.8)
        XCTAssertEqual(outputs.count, positions.count)
        for (position, output) in zip(positions, outputs) {
            let expected = max(0, 1 - position.x / SafetyMonitor.boundaryFadeWidth)
            XCTAssertEqual(output.cameraBlend, expected, accuracy: 1e-9)
            XCTAssertNil(output.notice)
            XCTAssertFalse(output.paused)
        }
    }

    func testBoundaryFadeAtTenCentimetresFromTheEdgeIsThreeQuarters() throws {
        var driver = driver(TorusGraph(), start: GridCell(x: 0, y: 1))
        let outputs = driver.walk(through: [Vec2(1, 3), Vec2(0.1, 3)], speed: 0.8)
        XCTAssertEqual(try XCTUnwrap(outputs.last).cameraBlend, 0.75, accuracy: 1e-9)
    }

    // MARK: Outside and railings

    func testSteppingOutsideShowsTheCameraKeepsTheRoomAndComingBackInResumes() throws {
        let start = PlayerState(room: TorusGraph().start, cell: GridCell(x: 0, y: 0))
        var driver = driver(TorusGraph(), columns: 2, rows: 2, start: start.cell)
        let out = try XCTUnwrap(driver.walk(through: [Vec2(1, 1), Vec2(-0.3, 1)], speed: 0.8).last)
        XCTAssertEqual(out.cameraBlend, 1)
        XCTAssertEqual(out.notice, SafetyNotice.outsidePlayArea)
        XCTAssertEqual(out.state, start)

        let back = try XCTUnwrap(driver.walk(through: [Vec2(-0.3, 1), Vec2(1, 1)], speed: 0.8).last)
        XCTAssertEqual(back.cameraBlend, 0)
        XCTAssertNil(back.notice)
        XCTAssertFalse(back.paused)
        XCTAssertEqual(back.state, start)
    }

    func testRailingOnABoundaryDoorwayReportsOutsideAndNeverChangesTheRoom() throws {
        let start = GridCell(x: 0, y: 0)
        let initial = PlayerState(room: TorusGraph().start, cell: start)
        // West and south are the two boundary doorways of the corner cell.
        for target in [Vec2(-0.3, 1), Vec2(1, -0.3)] {
            var driver = driver(TorusGraph(), columns: 2, rows: 2, start: start)
            let outputs = driver.walk(through: [Vec2(1, 1), target], speed: 0.8)
            XCTAssertTrue(outputs.allSatisfy { $0.state == initial && $0.crossed == nil })
            XCTAssertEqual(try XCTUnwrap(outputs.last).notice, SafetyNotice.outsidePlayArea)
        }
    }

    // MARK: Peek

    func testPeekShowsTheCameraWithoutNoticeOrPause() throws {
        var driver = driver(TorusGraph(), start: GridCell(x: 1, y: 1))
        let peeking = driver.walk(through: [Vec2(3, 3), Vec2(3.5, 3)], speed: 0.8, peeking: true)
        XCTAssertTrue(peeking.allSatisfy { $0.cameraBlend == 1 && $0.notice == nil && !$0.paused })

        let done = try XCTUnwrap(driver.walk(through: [Vec2(3.5, 3), Vec2(3, 3)], speed: 0.8).last)
        XCTAssertEqual(done.cameraBlend, 0)
    }

    // MARK: Walls and pillars

    func testWallIsNotPassableAndWalkingBackToTheOriginalCellClearsIt() throws {
        let origin = GridCell(x: 0, y: 1)
        let graph = TorusGraph()
        var driver = driver(graph, start: origin)
        let start = driver.monitor.state

        // Along y = 3.85 the east side of cell (0, 1) is wall: 0.85 m from the centre
        // line, beyond the 0.7 m half-width of the doorway.
        let through = driver.walk(through: [Vec2(1, 3.85), Vec2(3, 3.85)], speed: 0.8)
        let stuck = try XCTUnwrap(through.last)
        XCTAssertTrue(stuck.paused)
        XCTAssertEqual(stuck.cameraBlend, 1)
        XCTAssertEqual(stuck.notice, SafetyNotice.returnToCell(origin))
        XCTAssertTrue(through.allSatisfy { $0.state == start && $0.crossed == nil })

        // Walking back through the doorway opening, while displaced, is not a crossing.
        let back = driver.walk(through: [Vec2(3, 3.85), Vec2(1, 3)], speed: 0.8)
        let home = try XCTUnwrap(back.last)
        XCTAssertFalse(home.paused)
        XCTAssertNil(home.notice)
        XCTAssertEqual(home.cameraBlend, 0)
        XCTAssertTrue(back.allSatisfy { $0.crossed == nil })

        // A later legitimate crossing works.
        let later = driver.walk(through: [Vec2(1, 3), Vec2(3, 3)], speed: 0.8)
        XCTAssertEqual(later.compactMap(\.crossed), [.east])
        XCTAssertEqual(driver.monitor.state, try XCTUnwrap(start.crossing(.east, in: graph, grid: threeByThree)))
    }

    func testClippingAPillarCornerDisplacesTheCameraWithoutChangingTheRoom() throws {
        let origin = GridCell(x: 0, y: 0)
        var driver = driver(TorusGraph(), start: origin)
        let start = driver.monitor.state

        // The diagonal passes through the corner point (2, 2) where four cells meet.
        let outputs = driver.walk(through: [Vec2(1.5, 1.5), Vec2(2.5, 2.5)], speed: 0.8)
        let last = try XCTUnwrap(outputs.last)
        XCTAssertTrue(last.paused)
        XCTAssertEqual(last.cameraBlend, 1)
        XCTAssertEqual(last.notice, SafetyNotice.returnToCell(origin))
        XCTAssertTrue(outputs.allSatisfy { $0.state == start && $0.crossed == nil })
    }

    func testShutDoorDisplacesTheCameraAndLeavesTheRoom() throws {
        let origin = GridCell(x: 0, y: 1)
        let graph = HyperbolicGraph(buildRadius: 3, openRadius: 0)
        var driver = driver(graph, start: origin)
        let start = driver.monitor.state

        let outputs = driver.walk(through: [Vec2(1, 3), Vec2(3, 3)], speed: 0.8)
        let last = try XCTUnwrap(outputs.last)
        XCTAssertTrue(last.paused)
        XCTAssertEqual(last.cameraBlend, 1)
        XCTAssertEqual(last.notice, SafetyNotice.returnToCell(origin))
        XCTAssertTrue(outputs.allSatisfy { $0.state == start && $0.crossed == nil })
    }

    // MARK: Legitimate crossings

    func testWalkingThroughADoorwayCentreCrossesOnceAndCrossingBackRestoresTheState() throws {
        let graph = TorusGraph()
        var driver = driver(graph, start: GridCell(x: 0, y: 1))
        let start = driver.monitor.state
        let expected = try XCTUnwrap(start.crossing(.east, in: graph, grid: threeByThree))

        let there = driver.walk(through: [Vec2(1, 3), Vec2(3, 3)], speed: 0.8)
        XCTAssertEqual(there.compactMap(\.crossed), [.east])
        XCTAssertEqual(driver.monitor.state, expected)
        XCTAssertTrue(there.allSatisfy { $0.cameraBlend == 0 && $0.notice == nil && !$0.paused })

        let back = driver.walk(through: [Vec2(3, 3), Vec2(1, 3)], speed: 0.8)
        XCTAssertEqual(back.compactMap(\.crossed), [.west])
        XCTAssertEqual(driver.monitor.state, start)
    }

    func testKleinCrossingFlipsMirroredAndCrossingBackRestoresIt() throws {
        let graph = KleinGraph()
        var driver = driver(graph, start: GridCell(x: 0, y: 1))
        let start = driver.monitor.state

        let there = driver.walk(through: [Vec2(1, 3), Vec2(3, 3)], speed: 0.8)
        XCTAssertEqual(there.compactMap(\.crossed), [.east])
        XCTAssertTrue(driver.monitor.state.mirrored)
        XCTAssertEqual(driver.monitor.state, try XCTUnwrap(start.crossing(.east, in: graph, grid: threeByThree)))

        let back = driver.walk(through: [Vec2(3, 3), Vec2(1, 3)], speed: 0.8)
        XCTAssertEqual(back.compactMap(\.crossed), [.west])
        XCTAssertEqual(driver.monitor.state, start)
    }

    // MARK: Tracking and jumps

    func testLimitedTrackingShowsTheCameraAndPausesThenRecoversInTheSameCell() throws {
        let origin = GridCell(x: 0, y: 1)
        var driver = driver(TorusGraph(), start: origin)
        let start = driver.monitor.state
        _ = driver.walk(through: [Vec2(1, 3), Vec2(1.5, 3)], speed: 0.8)

        for quality in [TrackingQuality.limited, .unavailable] {
            let lost = driver.send(Vec2(1.5, 3), tracking: quality)
            XCTAssertTrue(lost.paused)
            XCTAssertEqual(lost.cameraBlend, 1)
            XCTAssertEqual(lost.notice, SafetyNotice.trackingLost)
        }

        let recovered = driver.send(Vec2(1.51, 3))
        XCTAssertFalse(recovered.paused)
        XCTAssertNil(recovered.notice)
        XCTAssertEqual(recovered.cameraBlend, 0)
        XCTAssertEqual(recovered.state, start)
    }

    func testHalfMetreJumpAcrossADoorwayPausesWithoutCrossingAndDisplacesUntilTheWalkerReturns() throws {
        let origin = GridCell(x: 0, y: 1)
        var driver = driver(TorusGraph(), start: origin)
        let start = driver.monitor.state
        let walked = driver.walk(through: [Vec2(1, 3), Vec2(1.8, 3)], speed: 0.8)

        // 0.5 m in one frame, landing in the neighbouring cell through the doorway line.
        let jump = driver.send(Vec2(2.3, 3))
        XCTAssertTrue(jump.paused)
        XCTAssertEqual(jump.notice, SafetyNotice.trackingLost)

        let landed = driver.send(Vec2(2.31, 3))
        XCTAssertTrue(landed.paused)
        XCTAssertEqual(landed.notice, SafetyNotice.returnToCell(origin))

        let back = driver.walk(through: [Vec2(2.31, 3), Vec2(1, 3)], speed: 0.8)
        let home = try XCTUnwrap(back.last)
        XCTAssertFalse(home.paused)
        XCTAssertNil(home.notice)

        XCTAssertTrue((walked + [jump, landed] + back).allSatisfy { $0.crossed == nil && $0.state == start })
    }

    func testJumpWithinTheSameCellPausesOnceThenResumes() {
        var driver = driver(TorusGraph(), start: GridCell(x: 0, y: 1))
        let start = driver.monitor.state
        _ = driver.send(Vec2(1, 3))

        let jump = driver.send(Vec2(1.31, 3))
        XCTAssertTrue(jump.paused)
        XCTAssertEqual(jump.notice, SafetyNotice.trackingLost)

        let next = driver.send(Vec2(1.32, 3))
        XCTAssertFalse(next.paused)
        XCTAssertNil(next.notice)
        XCTAssertEqual(next.state, start)
    }

    func testMoveOf29CentimetresInOneSampleIsNotAJump() {
        var driver = driver(TorusGraph(), start: GridCell(x: 0, y: 1))
        _ = driver.send(Vec2(1, 3))

        let moved = driver.send(Vec2(1.29, 3))
        XCTAssertFalse(moved.paused)
        XCTAssertNil(moved.notice)
    }

    // MARK: Pace

    func testWalkingAt1point5MetresPerSecondShowsSlowDownOnceTheWindowFills() throws {
        var driver = driver(TorusGraph(), start: GridCell(x: 1, y: 1))
        let outputs = driver.walk(through: [Vec2(2.1, 3), Vec2(3.9, 3)], speed: 1.5)

        let windowFrames = Int(SafetyMonitor.paceWindow * WalkDriver.frameRate)
        XCTAssertTrue(outputs.prefix(windowFrames).allSatisfy { $0.notice == nil })
        let fast = try XCTUnwrap(outputs.last)
        XCTAssertEqual(fast.notice, SafetyNotice.slowDown)
        XCTAssertEqual(fast.cameraBlend, 1)
        XCTAssertFalse(fast.paused)
    }

    func testSlowingBackToWalkingPaceClearsSlowDown() throws {
        var driver = driver(TorusGraph(), start: GridCell(x: 1, y: 1))
        _ = driver.walk(through: [Vec2(2.1, 3), Vec2(3.9, 3)], speed: 1.5)

        let slower = driver.walk(through: [Vec2(3.9, 3), Vec2(2.1, 3)], speed: 0.8)
        XCTAssertEqual(slower.first?.notice, SafetyNotice.slowDown)
        XCTAssertNil(try XCTUnwrap(slower.last).notice)
        XCTAssertEqual(try XCTUnwrap(slower.last).cameraBlend, 0)
    }

    func testWalkingSteadilyAt1point1MetresPerSecondNeverShowsSlowDown() {
        var driver = driver(TorusGraph(), start: GridCell(x: 1, y: 1))
        let outputs = driver.walk(through: [Vec2(2.1, 3), Vec2(3.9, 3)], speed: 1.1)
        XCTAssertTrue(outputs.allSatisfy { $0.notice == nil && !$0.paused && $0.cameraBlend == 0 })
    }

    // MARK: Priority

    func testTrackingLossWhileOutsideReportsTrackingLost() throws {
        var driver = driver(TorusGraph(), columns: 2, rows: 2, start: GridCell(x: 0, y: 0))
        _ = driver.walk(through: [Vec2(1, 1), Vec2(-0.3, 1)], speed: 0.8)

        let lost = driver.send(Vec2(-0.4, 1), tracking: .limited)
        XCTAssertEqual(lost.notice, SafetyNotice.trackingLost)
        XCTAssertEqual(lost.cameraBlend, 1)
        XCTAssertTrue(lost.paused)
    }
}

import BentAR
import BentWorld
import Foundation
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
        // Walking west at 0.8 m/s, the fade is wider by the outward speed times the reaction time.
        let width = SafetyMonitor.boundaryFadeWidth + 0.8 * SafetyMonitor.reactionTime
        for (position, output) in zip(positions, outputs) {
            let expected = max(0, 1 - position.x / width)
            XCTAssertEqual(output.cameraBlend, expected, accuracy: 1e-9)
            XCTAssertNil(output.notice)
            XCTAssertFalse(output.paused)
        }
    }

    func testBoundaryFadeAtTenCentimetresFromTheEdgeWhileWalkingOutIsSevenEighths() throws {
        var driver = driver(TorusGraph(), start: GridCell(x: 0, y: 1))
        let outputs = driver.walk(through: [Vec2(1, 3), Vec2(0.1, 3)], speed: 0.8)
        // The fade is 0.4 m plus 0.8 m/s times 0.5 s, so 0.8 m wide: 0.1 m from the edge is 1 - 0.1 / 0.8.
        // The walk's steps are whole frames, so its speed is 0.8 m/s only to within a fraction of a percent.
        XCTAssertEqual(try XCTUnwrap(outputs.last).cameraBlend, 0.875, accuracy: 1e-2)
    }

    func testSteppingBackwardsTowardsAnEdgeFadesEarlierThanWalkingForwards() throws {
        // Both walks go west at 0.8 m/s to 0.8 m from the edge, so the fade is 0.8 m wide. Facing west the phone is
        // at its very start. Facing east the body is 0.4 m from the edge, half way in.
        var forwards = driver(TorusGraph(), start: GridCell(x: 0, y: 0))
        let ahead = try XCTUnwrap(forwards.walk(through: [Vec2(1.6, 1), Vec2(0.8, 1)], speed: 0.8).last)
        XCTAssertEqual(ahead.cameraBlend, 0, accuracy: 1e-9)

        var backwards = driver(TorusGraph(), start: GridCell(x: 0, y: 0))
        backwards.face(Vec2(1, 0))
        var behind: SafetyOutput?
        for position in WalkDriver.positions(through: [Vec2(1.6, 1), Vec2(0.8, 1)], speed: 0.8) {
            behind = backwards.send(position)
        }
        XCTAssertEqual(try XCTUnwrap(behind).cameraBlend, 0.5, accuracy: 1e-9)
    }

    /// The hand of a player who stands still moves a centimetre or so. Every cell of every level's smallest square
    /// must show the rooms in full then, whichever way they face.
    func testStandingInTheMiddleOfAnyCellOfTheSmallestSquareShowsTheRoomsInFull() {
        for level in LevelKind.allCases {
            let side = level.gridSide
            let area = PlayArea(grid: PlayGrid(columns: side, rows: side), cellSize: level.cellRange.lowerBound)
            for x in 0..<side {
                for y in 0..<side {
                    for facing in [Vec2(1, 0), Vec2(-1, 0), Vec2(0, 1), Vec2(0, -1)] {
                        let cell = GridCell(x: x, y: y)
                        let graph = TorusGraph()
                        var driver = WalkDriver(monitor: SafetyMonitor(area: area, graph: graph,
                                                                       start: PlayerState(room: graph.start, cell: cell)))
                        driver.face(facing)
                        for frame in 0..<180 {
                            // One centimetre either way, once a second.
                            let sway = 0.01 * sin(2 * Double.pi * Double(frame) / WalkDriver.frameRate)
                            let output = driver.send(area.centre(of: cell) + Vec2(sway, sway))
                            XCTAssertEqual(output.cameraBlend, 0, accuracy: 1e-9, "\(level) \(cell) facing \(facing)")
                        }
                    }
                }
            }
        }
    }

    func testTheFadeStartsEarlierWhenWalkingOutwardInProportionToSpeed() throws {
        var driver = driver(TorusGraph(), start: GridCell(x: 0, y: 0))
        // Walking west at 0.8 m/s, the fade is 0.8 m wide, so at 0.7 m from the edge it is 1 - 0.7 / 0.8 = 0.125.
        let outputs = driver.walk(through: [Vec2(1.5, 1), Vec2(0.7, 1)], speed: 0.8)
        XCTAssertEqual(try XCTUnwrap(outputs.last).cameraBlend, 0.125, accuracy: 1e-9)
    }

    func testTheFadeIsNeverNarrowerThanFortyCentimetres() {
        var driver = driver(TorusGraph(), start: GridCell(x: 0, y: 0))
        driver.face(Vec2(-1, 0))
        // Standing still 0.3 m from the west edge, the fade is the full 0.4 m.
        _ = driver.send(Vec2(0.3, 1))
        XCTAssertEqual(driver.send(Vec2(0.3, 1)).cameraBlend, 0.25, accuracy: 1e-9)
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

        for loss in TrackingLoss.allCases {
            let lost = driver.send(Vec2(1.5, 3), tracking: .lost(loss))
            XCTAssertTrue(lost.paused)
            XCTAssertEqual(lost.cameraBlend, 1)
            XCTAssertEqual(lost.notice, SafetyNotice.trackingLost(loss))
        }

        // Tracking is back at the same spot: the walk waits for the hold, with the camera shown.
        let returned = driver.send(Vec2(1.51, 3))
        XCTAssertTrue(returned.paused)
        XCTAssertEqual(returned.notice, SafetyNotice.trackingLost(.unavailable), "the reason last lost stays for the hold")
        XCTAssertEqual(returned.cameraBlend, 1)

        // A second later the walk goes on, in the same cell.
        let recovered = (0..<61).map { _ in driver.send(Vec2(1.51, 3)) }.last!
        XCTAssertFalse(recovered.paused)
        XCTAssertNil(recovered.notice)
        XCTAssertEqual(recovered.cameraBlend, 0)
        XCTAssertEqual(recovered.state, start)
    }

    func testTrackingBackWithin30CentimetresOfTheLastTrustedPositionIsNotAJump() {
        var driver = driver(TorusGraph(), start: GridCell(x: 0, y: 1))
        _ = driver.send(Vec2(1, 3))
        _ = driver.send(Vec2(1.1, 3), tracking: .lost(.limited))
        // The last trusted position was 1.0 m. Back at 1.25 m is 25 cm away, so the walk waits but does not latch.
        let returned = driver.send(Vec2(1.25, 3))
        XCTAssertEqual(returned.notice, SafetyNotice.trackingLost(.limited))
        XCTAssertTrue(returned.paused)
        XCTAssertNotEqual(returned.notice, SafetyNotice.checkSpace)
    }

    func testTrackingBackMoreThan30CentimetresFromTheLastTrustedPositionLatchesCheckSpace() throws {
        let origin = GridCell(x: 0, y: 1)
        var driver = driver(TorusGraph(), start: origin)
        let start = driver.monitor.state
        _ = driver.walk(through: [Vec2(1, 3), Vec2(1.2, 3)], speed: 0.8)
        _ = driver.send(Vec2(1.2, 3), tracking: .lost(.limited))

        // Tracking returns 0.5 m away from where it was lost.
        let back = driver.send(Vec2(1.7, 3))
        XCTAssertTrue(back.paused)
        XCTAssertEqual(back.notice, SafetyNotice.checkSpace)
        XCTAssertEqual(back.cameraBlend, 1)
        XCTAssertEqual(back.state, start)
    }

    func testAJumpLatchesCheckSpaceUntilTheSpaceIsConfirmed() throws {
        var driver = driver(TorusGraph(), start: GridCell(x: 0, y: 1))
        let start = driver.monitor.state
        let walked = driver.walk(through: [Vec2(1, 3), Vec2(1.2, 3)], speed: 0.8)

        // 0.5 m in one frame, and the phone then stays still: the walk does not resume on its own.
        let jump = driver.send(Vec2(1.7, 3))
        XCTAssertTrue(jump.paused)
        XCTAssertEqual(jump.notice, SafetyNotice.checkSpace)
        XCTAssertEqual(jump.cameraBlend, 1)
        XCTAssertNil(jump.crossed)
        let stays = (0..<120).map { _ in driver.send(Vec2(1.7, 3)) }
        XCTAssertTrue(stays.allSatisfy { $0.paused && $0.notice == SafetyNotice.checkSpace })
        XCTAssertTrue(driver.monitor.trust.needsRecheck)
        XCTAssertTrue((walked + [jump] + stays).allSatisfy { $0.state == start })

        // The player confirms the grid. The next sample starts the walk afresh, with no notice.
        driver.confirmSpace()
        let resumed = driver.send(Vec2(1.7, 3))
        XCTAssertFalse(resumed.paused)
        XCTAssertNil(resumed.notice)
        XCTAssertFalse(driver.monitor.trust.needsRecheck)
        XCTAssertEqual(resumed.state, start)
    }

    func testHalfMetreJumpAcrossADoorwayLatchesWithoutCrossingAndHoldsUntilConfirmed() throws {
        let origin = GridCell(x: 0, y: 1)
        var driver = driver(TorusGraph(), start: origin)
        let start = driver.monitor.state
        let walked = driver.walk(through: [Vec2(1, 3), Vec2(1.8, 3)], speed: 0.8)

        // 0.5 m in one frame, landing in the neighbouring cell through the doorway line.
        let jump = driver.send(Vec2(2.3, 3))
        XCTAssertTrue(jump.paused)
        XCTAssertEqual(jump.notice, SafetyNotice.checkSpace)

        let landed = driver.send(Vec2(2.31, 3))
        XCTAssertTrue(landed.paused)
        XCTAssertEqual(landed.notice, SafetyNotice.checkSpace)
        XCTAssertTrue((walked + [jump, landed]).allSatisfy { $0.crossed == nil && $0.state == start })

        // Once the player confirms, the walk back is judged as walking, and the room does not change.
        driver.confirmSpace()
        let back = driver.walk(through: [Vec2(2.31, 3), Vec2(1, 3)], speed: 0.8)
        let home = try XCTUnwrap(back.last)
        XCTAssertFalse(home.paused)
        XCTAssertNil(home.notice)

        XCTAssertTrue(back.allSatisfy { $0.crossed == nil && $0.state == start })
    }

    func testJumpWithinTheSameCellLatchesUntilTheSpaceIsConfirmed() {
        var driver = driver(TorusGraph(), start: GridCell(x: 0, y: 1))
        let start = driver.monitor.state
        _ = driver.send(Vec2(1, 3))

        let jump = driver.send(Vec2(1.31, 3))
        XCTAssertTrue(jump.paused)
        XCTAssertEqual(jump.notice, SafetyNotice.checkSpace)

        let stillLatched = driver.send(Vec2(1.32, 3))
        XCTAssertTrue(stillLatched.paused)
        XCTAssertEqual(stillLatched.notice, SafetyNotice.checkSpace)

        driver.confirmSpace()
        let next = driver.send(Vec2(1.32, 3))
        XCTAssertFalse(next.paused)
        XCTAssertNil(next.notice)
        XCTAssertEqual(next.state, start)
    }

    func testTheWalkStaysPausedForASecondAfterTrackingReturnsAndNothingCrossesInThatTime() {
        var driver = driver(TorusGraph(), start: GridCell(x: 0, y: 1))
        let start = driver.monitor.state
        _ = driver.walk(through: [Vec2(1, 3), Vec2(1.5, 3)], speed: 0.8)
        _ = driver.send(Vec2(1.5, 3), tracking: .lost(.limited))

        // Tracking returns, and the player walks straight through the doorway within the second.
        let outputs = driver.walk(through: [Vec2(1.5, 3), Vec2(2.4, 3)], speed: 0.8)
        let hold = outputs.prefix(60)
        XCTAssertTrue(hold.allSatisfy { $0.paused && $0.notice == SafetyNotice.trackingLost(.limited) && $0.cameraBlend == 1 })
        XCTAssertTrue(outputs.allSatisfy { $0.crossed == nil })
        XCTAssertEqual(driver.monitor.state, start)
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

    /// The phone circles the body at arm's length while the player turns, so either it or the point behind it is
    /// quick, but never both. About 0.2 m is the worst lead, where the two are equally quick.
    func testAHalfTurnOnTheSpotNeverShowsSlowDownHoweverFarAheadThePhoneIsHeld() {
        let body = Vec2(3, 3)
        let turnFrames = Int((0.7 * WalkDriver.frameRate).rounded())
        let paces: [(name: String, eased: (Double) -> Double)] = [("steady", { $0 }), ("eased", { $0 * $0 * (3 - 2 * $0) })]
        for pace in paces {
            for lead in stride(from: 0.0, through: 0.5, by: 0.05) {
                var driver = driver(TorusGraph(), start: GridCell(x: 1, y: 1))
                var outputs: [SafetyOutput] = []
                // Still for a second first, so that the pace window is full when the turn begins, and after it.
                for frame in -60...(turnFrames + 60) {
                    let share = min(max(Double(frame) / Double(turnFrames), 0), 1)
                    let angle = Double.pi * pace.eased(share)
                    let facing = Vec2(cos(angle), sin(angle))
                    driver.face(facing)
                    outputs.append(driver.send(body + facing * lead))
                }
                XCTAssertTrue(outputs.allSatisfy { $0.notice == nil }, "a \(pace.name) turn, \(lead) m ahead")
            }
        }
    }

    func testWalkingStraightAt1point4MetresPerSecondShowsSlowDownWhicheverWayThePhonePoints() throws {
        for facing in [Vec2(1, 0), Vec2(0, 1), Vec2(0, -1)] {
            var driver = driver(TorusGraph(), start: GridCell(x: 1, y: 1))
            driver.face(facing)
            let outputs = WalkDriver.positions(through: [Vec2(2.1, 3), Vec2(3.9, 3)], speed: 1.4).map { driver.send($0) }
            XCTAssertEqual(try XCTUnwrap(outputs.last).notice, SafetyNotice.slowDown, "facing \(facing)")
        }
    }

    // MARK: Priority

    func testTrackingLossWhileOutsideReportsTrackingLost() throws {
        var driver = driver(TorusGraph(), columns: 2, rows: 2, start: GridCell(x: 0, y: 0))
        _ = driver.walk(through: [Vec2(1, 1), Vec2(-0.3, 1)], speed: 0.8)

        let lost = driver.send(Vec2(-0.4, 1), tracking: .lost(.limited))
        XCTAssertEqual(lost.notice, SafetyNotice.trackingLost(.limited))
        XCTAssertEqual(lost.cameraBlend, 1)
        XCTAssertTrue(lost.paused)
    }
}

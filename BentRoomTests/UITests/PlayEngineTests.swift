import BentAR
import BentLevels
import BentRender
@testable import BentUI
import BentWorld
import XCTest

final class PlayEngineTests: XCTestCase {
    private let space = PlaySpace.scripted(area: loopArea)
    private let projection = Mat4.perspective(verticalFieldOfView: 1, aspect: 1, near: 0.01, far: 30)

    /// An engine for loop, started in the middle of the cell that holds `start`, then walked to `start` so that
    /// the walk ends at time 0. The session starts on the first pose, at the cell's middle, and every later
    /// pose is a walk of at most half a metre a second, with no jump.
    private func started(at start: Vec2 = Vec2(0.6, 0.6)) -> PlayEngine {
        var engine = PlayEngine(level: .loop, space: space, mode: .story)
        let centre = space.area.centre(of: space.area.cell(containing: start) ?? GridCell(x: 0, y: 0))
        let duration = (start - centre).length / 0.5
        engine.update(cameraPose(centre, time: -duration), peeking: false, actions: [])
        for pose in walk(from: centre, to: start, speed: 0.5, startTime: -duration).dropFirst() {
            engine.update(pose, peeking: false, actions: [])
        }
        XCTAssertTrue(engine.started, "the level starts in the middle of a cell")
        return engine
    }

    /// Feeds poses one at a time, and returns the notice after each.
    @discardableResult
    private func notices(_ engine: inout PlayEngine, _ poses: [PoseFrame]) -> [String?] {
        poses.map { pose in
            engine.update(pose, peeking: false, actions: [])
            return engine.hud?.notice
        }
    }

    func testNoticeForSlowWalkingIsShownAboveThePaceLimit() {
        var engine = started()
        // Two metres a second east from the centre of cell (0, 0). The window fills after half a second.
        let poses = walk(from: Vec2(0.6, 0.6), to: Vec2(2.2, 0.6), speed: 2, startTime: 1 / 60)
        XCTAssertTrue(notices(&engine, poses).contains(Words.slowDown))
    }

    func testNoticeForLeavingThePlayAreaIsShown() {
        var engine = started()
        let poses = walk(from: Vec2(0.6, 0.6), to: Vec2(2.6, 0.6), speed: 0.5, startTime: 1 / 60)
        XCTAssertTrue(notices(&engine, poses).contains(Words.outsidePlayArea))
    }

    func testNoticeForLosingTrackingIsShownAndTheRoomsFadeAtOnce() {
        // Away from the edges, so that the body margin does not fade the rooms.
        var engine = started(at: Vec2(1.0, 1.0))
        engine.update(cameraPose(Vec2(1.0, 1.0), time: 1 / 60), peeking: false, actions: [])
        engine.update(cameraPose(Vec2(1.0, 1.0), time: 1), peeking: false, actions: [])
        XCTAssertEqual(engine.opacity, 1, "the rooms have faded in")
        engine.update(cameraPose(Vec2(1.0, 1.0), time: 2, tracking: .lost(.limited)), peeking: false, actions: [])
        XCTAssertEqual(engine.hud?.notice, Words.tracking(.limited))
        XCTAssertEqual(engine.opacity, 0, "the rooms go at once when tracking is lost")
        XCTAssertNil(engine.scene(projection: projection))
    }

    func testTheTrackingNoticeAndTheRoomsStayHiddenForASecondAfterTrackingReturns() {
        // Away from the edges, and the jump stays in the first cell: the body margin of an edge fades the rooms.
        var engine = started(at: Vec2(0.5, 1.0))
        engine.update(cameraPose(Vec2(0.5, 1.0), time: 1 / 60), peeking: false, actions: [])
        engine.update(cameraPose(Vec2(0.5, 1.0), time: 1), peeking: false, actions: [])
        engine.update(cameraPose(Vec2(0.5, 1.0), time: 2, tracking: .lost(.limited)), peeking: false, actions: [])
        // Tracking is back at 2.5 s and the phone has not moved.
        engine.update(cameraPose(Vec2(0.5, 1.0), time: 2.5), peeking: false, actions: [])
        XCTAssertEqual(engine.hud?.notice, Words.tracking(.limited), "the notice is still up just after tracking returns")
        XCTAssertEqual(engine.opacity, 0, "the rooms stay hidden")
        engine.update(cameraPose(Vec2(0.5, 1.0), time: 3.4), peeking: false, actions: [])
        XCTAssertEqual(engine.hud?.notice, Words.tracking(.limited), "still up within the second")
        engine.update(cameraPose(Vec2(0.5, 1.0), time: 3.6), peeking: false, actions: [])
        XCTAssertNil(engine.hud?.notice, "the notice goes a second after tracking returned")
    }

    func testAJumpInPositionAsksThePlayerToCheckTheSpaceWithNoReturnArrow() throws {
        var engine = started()
        engine.update(cameraPose(Vec2(0.6, 0.6), time: 1 / 60), peeking: false, actions: [])
        engine.update(cameraPose(Vec2(1.1, 0.6), time: 2 / 60), peeking: false, actions: [])
        XCTAssertEqual(engine.hud?.notice, Words.checkSpace)
        XCTAssertNil(engine.hud?.returnArrow, "a jump gives no way back, because the position is not trusted")
        XCTAssertEqual(engine.opacity, 0)
        XCTAssertTrue(engine.needsRecheck)
    }

    func testConfirmingTheSpaceLetsTheWalkGoOn() {
        // Away from the edges, and the jump stays in the first cell: the body margin of an edge fades the rooms.
        var engine = started(at: Vec2(0.5, 1.0))
        engine.update(cameraPose(Vec2(0.5, 1.0), time: 1 / 60), peeking: false, actions: [])
        engine.update(cameraPose(Vec2(0.9, 1.0), time: 2 / 60), peeking: false, actions: [])
        engine.confirmSpace()
        XCTAssertFalse(engine.needsRecheck)
        engine.update(cameraPose(Vec2(0.9, 1.0), time: 3 / 60), peeking: false, actions: [])
        XCTAssertNil(engine.hud?.notice)
        XCTAssertFalse(engine.frame?.safety.paused ?? true)
    }

    func testAJumpBeforeTheLevelStartsShowsTheCheckNotTheGridHint() {
        // The carried sample is outside the grid, and the first sample is on the grid: a jump.
        let carried = PositionTrust(carrying: PoseSample(position: Vec2(-0.9, 0.6), height: 1.4, time: 0,
                                                         tracking: .normal))
        var engine = PlayEngine(level: .loop, space: space, mode: .story, carrying: carried)
        engine.update(cameraPose(Vec2(0.8, 0.6), time: 1 / 60), peeking: false, actions: [])
        XCTAssertEqual(engine.hud?.notice, Words.checkSpace)
        XCTAssertFalse(engine.started)
        XCTAssertTrue(engine.needsRecheck)
    }

    func testNoticeForWalkingIntoAWallIsShownAndTheArrowPointsBack() throws {
        var engine = started(at: Vec2(0.1, 0.6))
        // Straight north from cell (0, 0), off the doorway. The wall is at 1.2 m.
        let poses = walk(from: Vec2(0.1, 0.6), to: Vec2(0.1, 1.3), speed: 0.5, startTime: 1 / 60)
        notices(&engine, poses)
        XCTAssertEqual(engine.hud?.notice, Words.noWayThrough)
        // The phone faces north and the cell centre is south-east, so the arrow turns clockwise by about 145 degrees.
        let arrow = try XCTUnwrap(engine.hud?.returnArrow)
        XCTAssertEqual(arrow * 180 / .pi, 145, accuracy: 3)
    }

    func testTheRoomDoesNotChangeWhenTheWalkIsRefused() {
        var engine = started(at: Vec2(0.1, 0.6))
        let before = engine.frame?.safety.state
        notices(&engine, walk(from: Vec2(0.1, 0.6), to: Vec2(0.1, 1.3), speed: 0.5, startTime: 1 / 60))
        XCTAssertEqual(engine.frame?.safety.state, before)
    }

    func testTheSceneIsNotBuiltBeforeTheLevelStarts() {
        var engine = PlayEngine(level: .loop, space: space, mode: .story)
        engine.update(cameraPose(Vec2(-1, 0.6), time: 0), peeking: false, actions: [])
        XCTAssertEqual(engine.hud?.notice, Words.stepIntoGrid, "the walls are not known before the start")
        // The camera is 1.6 m west of the middle of cell (0, 0), and the phone faces north, so the arrow is due east.
        XCTAssertEqual(try XCTUnwrap(engine.hud?.returnArrow), Double.pi / 2, accuracy: 1e-9,
                       "the arrow leads to the middle of the nearest cell")
        XCTAssertNil(engine.scene(projection: projection))
    }

    func testBeforeTheStartSwayAtThePlacingSpotNeverChangesTheNoticeOrSwingsTheArrow() throws {
        // The middle of the near edge of a 2.4 m square: the line between the two cells on each side.
        var engine = PlayEngine(level: .loop, space: space, mode: .story)
        let spot = Vec2(1.2, 0.6)
        // One centimetre of sway, round the spot and back, for several seconds.
        let sway = [Vec2(0.01, 0), Vec2(0, 0.01), Vec2(-0.01, 0), Vec2(0, -0.01)]
        var arrows: [Double] = []
        for i in 0..<600 {
            let position = spot + sway[i % sway.count]
            engine.update(cameraPose(position, time: Double(i) / 60), peeking: false, actions: [])
            XCTAssertFalse(engine.started)
            XCTAssertEqual(engine.hud?.notice, Words.stepIntoGrid, "sample \(i)")
            arrows.append(try XCTUnwrap(engine.hud?.returnArrow))
        }
        // The arrow may move by one 5 degree step, but it never swings to the other cell, which is a quarter turn away.
        let first = arrows[0]
        for arrow in arrows {
            XCTAssertEqual(arrow, first, accuracy: PlayEngine.arrowStep * 1.01)
        }
    }

    func testTheObjectiveIsHiddenBeforeTheLevelStartsAndShownAfter() throws {
        // Standing on the line between two cells, then walking into the middle of the first one.
        var engine = PlayEngine(level: .loop, space: space, mode: .story)
        engine.update(cameraPose(Vec2(1.2, 0.6), time: 0), peeking: false, actions: [])
        XCTAssertNil(engine.hud?.objective, "nothing can be done before the level starts")
        for pose in walk(from: Vec2(1.2, 0.6), to: Vec2(0.6, 0.6), speed: 0.5, startTime: 1 / 60) {
            engine.update(pose, peeking: false, actions: [])
            if !engine.started {
                XCTAssertNil(engine.hud?.objective, "nothing can be done before the level starts")
            }
        }
        XCTAssertTrue(engine.started)
        XCTAssertEqual(engine.hud?.objective, Words.objective(try XCTUnwrap(engine.frame).objective))
        XCTAssertNotNil(engine.hud?.objective)
    }

    func testTheSceneIsDrawnFromTheLastTrustedEyeWhileTheCameraIsDisplaced() throws {
        var engine = started(at: Vec2(0.1, 0.5))
        // Walk north to the trusted eye at plan (0.1, 1.0). Cell (0, 0) ends at 1.2 m, and the doorway
        // opening does not reach x = 0.1, so the next sample at (0.1, 1.25) is in the wall.
        let trusted = walk(through: [Vec2(0.1, 0.5), Vec2(0.1, 1.0)], speed: 0.5, startTime: 1 / 60)
        notices(&engine, trusted)
        engine.update(cameraPose(Vec2(0.1, 1.25), time: trusted.last!.time + 1 / 60), peeking: false, actions: [])
        XCTAssertEqual(engine.hud?.notice, Words.noWayThrough)
        let scene = try XCTUnwrap(engine.scene(projection: projection))
        // The scene is centred on cell (0, 0). The trusted eye is at (-0.5, 1.4, -0.4), not the displaced one at (-0.5, 1.4, -0.65).
        assertVector(scene.camera.eye, SIMD3(-0.5, 1.4, -0.4))
    }

    func testEachFrameHasNoticeFreeScriptedRunsThroughEveryLevel() {
        for level in LevelKind.allCases {
            let walk = ScriptedWalk(level: level)
            var engine = PlayEngine(level: level, space: walk.space, mode: .story)
            var lowest = (opacity: 1.0, index: 0, plan: Vec2.zero)
            var doors = 0
            // The rooms fade in from the first pose the level is started on, so the lowest opacity is
            // read only once that fade has finished.
            var shownFrom: Double?
            for (index, pose) in walk.poses.enumerated() {
                engine.update(pose, peeking: false, actions: walk.actions(at: index))
                let frame = engine.frame!
                XCTAssertNil(frame.safety.notice, "\(level) frame \(index)")
                XCTAssertFalse(frame.safety.paused, "\(level) frame \(index)")
                if engine.started, shownFrom == nil { shownFrom = pose.time }
                // Near an edge, the phone or the body is in the boundary fade, so the camera may take the whole view.
                let phone = walk.space.frame.toPlayArea(pose.planPosition)
                let body = phone - engine.space.heading(pose) * SafetyMonitor.bodyReach
                let nearEdge = min(walk.space.area.distanceInsideBoundary(phone),
                                   walk.space.area.distanceInsideBoundary(body)) < SafetyMonitor.boundaryFadeWidth
                if let shownFrom, pose.time - shownFrom >= RoomFade.duration, !nearEdge,
                   engine.opacity < lowest.opacity {
                    lowest = (engine.opacity, index, pose.planPosition)
                }
                for sound in engine.takeSounds() {
                    if case .door = sound { doors += 1 }
                }
            }
            XCTAssertTrue(engine.completed, "\(level) must complete")
            XCTAssertGreaterThan(lowest.opacity, 0, "\(level): opacity fell to 0 at frame \(lowest.index), away from the edges")
        }
    }

    func testTheWayBackArrowPointsBackInsideTheAreaWhenOutside() throws {
        var engine = started()
        let leave = walk(from: Vec2(0.6, 0.6), to: Vec2(2.6, 0.6), speed: 0.5, startTime: 1 / 60)
        notices(&engine, leave)
        // Still outside, now turned to face north: the edge point to return to is due west, so the arrow turns anticlockwise.
        let still = cameraPose(Vec2(2.6, 0.6), time: leave.last!.time + 1 / 60)
        engine.update(still, peeking: false, actions: [])
        XCTAssertEqual(engine.hud?.notice, Words.outsidePlayArea)
        let arrow = try XCTUnwrap(engine.hud?.returnArrow)
        XCTAssertEqual(arrow, -Double.pi / 2, accuracy: 1e-9)
    }

    func testTheCompassArrowTurnsClockwiseFromTheHeading() {
        // Facing north, a target due east is a quarter turn clockwise.
        XCTAssertEqual(PlayEngine.clockwiseAngle(from: Vec2(0, 1), to: Vec2(1, 0)), Double.pi / 2, accuracy: 1e-9)
        // Facing east, a target due north is a quarter turn anticlockwise.
        XCTAssertEqual(PlayEngine.clockwiseAngle(from: Vec2(1, 0), to: Vec2(0, 1)), -Double.pi / 2, accuracy: 1e-9)
    }

    func testTheHintButtonFollowsTheSessionAndIgnoresTapsOutsideThePlayArea() {
        let bent = PlaySpace.scripted(area: PlayArea(grid: PlayGrid(columns: 3, rows: 3), cellSize: 1.0))
        var engine = PlayEngine(level: .bent, space: bent, mode: .story)
        engine.update(cameraPose(Vec2(1.5, 1.5), time: 0), peeking: false, actions: [])
        XCTAssertEqual(engine.hud?.hint, false, "the pillar circuit offers the hint, and it starts off")
        engine.update(cameraPose(Vec2(1.5, 1.5), time: 1 / 60), peeking: false, actions: [.toggleHint])
        XCTAssertEqual(engine.hud?.hint, true)
        XCTAssertEqual(engine.frame?.hintOn, true, "the session holds the hint")

        // Out through the west doorway, which has a railing: outside the play area the session ignores taps,
        // so the hint must not change either.
        let leave = walk(through: [Vec2(1.5, 1.5), Vec2(-0.2, 1.5)], speed: 0.5, startTime: 2 / 60)
        for pose in leave {
            engine.update(pose, peeking: false, actions: [])
        }
        XCTAssertEqual(engine.frame?.safety.notice, .outsidePlayArea)
        engine.update(cameraPose(Vec2(-0.2, 1.5), time: leave.last!.time + 1 / 60), peeking: false, actions: [.toggleHint])
        XCTAssertEqual(engine.hud?.hint, true, "the tap outside the play area does not toggle the hint")
    }

    func testAMessageGoesWhenTheObjectiveItCameWithIsOver() {
        var hold: PlayEngine.MessageHold?
        XCTAssertEqual(PlayEngine.messageShown(.fourTurnsNotHome, objective: .circlePillar(doors: 0), hold: &hold),
                       .fourTurnsNotHome)
        XCTAssertNil(PlayEngine.messageShown(.fourTurnsNotHome, objective: .findBeacon, hold: &hold),
                     "the message about the pillars does not stay over the beacon")
        XCTAssertNil(PlayEngine.messageShown(nil, objective: .findBeacon, hold: &hold))
        XCTAssertEqual(PlayEngine.messageShown(.fiveDoorsHome, objective: .findBeacon, hold: &hold), .fiveDoorsHome)
    }

    func testAMessageReplacingAnotherUnderTheSameObjectiveIsShown() {
        var hold: PlayEngine.MessageHold?
        _ = PlayEngine.messageShown(.fourTurnsNotHome, objective: .circlePillar(doors: 4), hold: &hold)
        XCTAssertEqual(PlayEngine.messageShown(.fiveDoorsHome, objective: .findBeacon, hold: &hold), .fiveDoorsHome,
                       "a new message is shown even though the objective changed in the same update")
    }

    func testTheFiveDoorsMessageIsShownWhenTheFifthDoorFollowsTheFourTurnsMessage() throws {
        // Bent's scripted walk: the fourth door says "not home", and the fifth door changes the objective
        // in the same update as it says "home". The second message must reach the screen.
        let walk = ScriptedWalk(level: .bent)
        var engine = PlayEngine(level: .bent, space: walk.space, mode: .story)
        var shown: [String] = []
        for (index, pose) in walk.poses.enumerated() {
            engine.update(pose, peeking: false, actions: walk.actions(at: index))
            if let message = engine.hud?.message, shown.last != message { shown.append(message) }
        }
        let notHome = try XCTUnwrap(Words.message(.fourTurnsNotHome))
        let fiveDoors = try XCTUnwrap(Words.message(.fiveDoorsHome))
        XCTAssertEqual(shown.prefix(2), [notHome, fiveDoors])
    }

    func testTheEdgeNoticeComesOnAtHalfTheFadeAndGoesOnlyBelowThreeTenths() {
        XCTAssertFalse(PlayEngine.showsEdgeNotice(blend: 0.49, wasShown: false, completed: false))
        XCTAssertTrue(PlayEngine.showsEdgeNotice(blend: 0.5, wasShown: false, completed: false))
        XCTAssertTrue(PlayEngine.showsEdgeNotice(blend: 0.4, wasShown: true, completed: false),
                      "between the two limits it stays as it was, so it does not flicker")
        XCTAssertFalse(PlayEngine.showsEdgeNotice(blend: 0.4, wasShown: false, completed: false))
        XCTAssertFalse(PlayEngine.showsEdgeNotice(blend: 0.29, wasShown: true, completed: false))
    }

    func testTheEdgeNoticeIsNeverUpOnceTheLevelIsComplete() {
        XCTAssertFalse(PlayEngine.showsEdgeNotice(blend: 1, wasShown: true, completed: true))
    }

    func testTheEdgeNoticeShowsNearTheEdgeAndGoesWhenThePlayerIsBackInTheMiddle() {
        var engine = started()
        let out = walk(from: Vec2(0.6, 0.6), to: Vec2(2.25, 0.6), speed: 0.5, startTime: 1 / 60)
        notices(&engine, out)
        XCTAssertEqual(engine.hud?.notice, Words.edgeOfSpace)

        let back = walk(from: Vec2(2.25, 0.6), to: Vec2(1.2, 0.6), speed: 0.5, startTime: out.last!.time + 1 / 60)
        notices(&engine, back)
        XCTAssertNil(engine.hud?.notice)
    }

    func testARealNoticeReplacesTheEdgeNotice() {
        var engine = started()
        let out = walk(from: Vec2(0.6, 0.6), to: Vec2(2.45, 0.6), speed: 0.5, startTime: 1 / 60)
        notices(&engine, out)
        XCTAssertEqual(engine.frame?.safety.notice, .outsidePlayArea)
        XCTAssertEqual(engine.hud?.notice, Words.outsidePlayArea)
    }
}

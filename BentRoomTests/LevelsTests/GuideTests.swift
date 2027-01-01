import BentAR
import BentLevels
import BentRender
import BentWorld
import XCTest

final class GuideTests: XCTestCase {
    /// A player who knows nothing but what the guide points at: walks where it leads, and presses the one button
    /// when it is offered. Returns each objective with the kind of thing the guide pointed at, as they changed.
    private func follow(_ level: LevelKind, area: PlayArea, start: Vec2,
                        file: StaticString = #filePath, line: UInt = #line) -> [String] {
        var walk = TestWalk(level: level, area: area, start: start, guided: true)
        var steps: [String] = []
        for _ in 0..<40 {
            let frame = walk.frames.last!
            if frame.completed { return steps }
            let state = frame.safety.state
            let step: String
            switch frame.guide {
            case .doorway(let edge)?:
                step = "\(frame.objective) door"
                let doorway = area.centre(of: state.cell) + area.layout.doorwayCentre(edge)
                walk.walk(through: [doorway, area.centre(of: state.cell.stepped(edge))])
            case .object(let point)?:
                step = "\(frame.objective) object"
                let away = walk.position - point
                walk.walk(through: [point + away * (min(0.3, away.length) / max(away.length, 1e-9))])
                if walk.frames.last!.canAct { walk.act(.primary) }
            case nil:
                step = "\(frame.objective) here"
                XCTAssertTrue(frame.canAct, "with nowhere to go there is something to press", file: file, line: line)
                walk.act(.primary)
            }
            if steps.last != step { steps.append(step) }
            XCTAssertFalse(walk.frames.contains { $0.safety.paused }, "the guide led into a wall at \(step)", file: file, line: line)
        }
        XCTFail("the guide did not finish \(level)", file: file, line: line)
        return steps
    }

    func testFollowingOnlyTheGuideFinishesLoop() {
        // The walk through the doorway passes within reach of the lantern, which ends the level.
        XCTAssertEqual(follow(.loop, area: twoByTwo, start: Vec2(0.28, 0.28)),
                       ["putDownLantern here", "findLantern door"])
    }

    func testFollowingOnlyTheGuideFinishesFlipFromEveryCell() {
        for cell in [GridCell(x: 0, y: 0), GridCell(x: 1, y: 0), GridCell(x: 0, y: 1), GridCell(x: 1, y: 1)] {
            XCTAssertEqual(follow(.flip, area: twoByTwo, start: twoByTwo.centre(of: cell)),
                           ["pickUpKey object", "openLock object", "passMirror door", "retryLock object"], "\(cell)")
        }
    }

    func testFollowingOnlyTheGuideFinishesBent() {
        let steps = follow(.bent, area: bentArea, start: bentArea.centre(of: GridCell(x: 1, y: 1)))
        XCTAssertEqual(steps, (0..<5).map { "circlePillar(doors: \($0)) door" } + ["findBeacon door", "returnHome door"])
    }

    func testTheWayIsShownFromTheStartOnlyWhenGuidedAndTheButtonHidesIt() {
        for level in [LevelKind.flip, .bent] {
            let area = level == .bent ? bentArea : twoByTwo
            let start = area.centre(of: GridCell(x: 0, y: 0))
            let plain = TestWalk(level: level, area: area, start: start).frames[0]
            XCTAssertNil(plain.compass)
            XCTAssertTrue(plain.hintAvailable, "the way can be asked for at every step")
            XCTAssertFalse(plain.props.contains { $0.shown == .onlyInEyeRoom })

            var walk = TestWalk(level: level, area: area, start: start, guided: true)
            XCTAssertNotNil(walk.frames[0].compass)
            XCTAssertEqual(walk.frames[0].props.filter { $0.shown == .onlyInEyeRoom }.map(\.mesh),
                           (level == .bent ? [PropKeys.guidePath] : []) + [PropKeys.guideMarker])
            walk.act(.toggleHint)
            XCTAssertNil(walk.frames.last!.compass)
        }
    }

    /// The path leads through the doorway it means, in every turned or mirrored room.
    func testThePathLeadsThroughTheGuidesDoorway() throws {
        var walk = TestWalk(level: .bent, area: bentArea, start: bentArea.centre(of: GridCell(x: 1, y: 1)), guided: true)
        for _ in 0..<7 {
            let frame = walk.frames.last!
            let state = frame.safety.state
            guard case .doorway(let edge)? = frame.guide else { return XCTFail("no doorway") }
            let path = try XCTUnwrap(prop(PropKeys.guidePath, in: frame))
            XCTAssertEqual(path.room, state.room)
            for (along, expected) in [(0.0, 0.5), (0.4, 0.9)] {
                let point = path.transform.transformPoint(SIMD3(Float(along), 0, 0))
                let place = state.pose.apply(Vec2(Double(point.x), Double(-point.z)))
                XCTAssertEqual((place - edge.direction * expected).length, 0, accuracy: 1e-5)
            }
            walk.walk(through: [bentArea.centre(of: state.cell) + bentArea.layout.doorwayCentre(edge),
                                bentArea.centre(of: state.cell.stepped(edge))])
        }
    }

    func testStandingInADoorwayTheArrowStillPointsThroughIt() {
        var walk = TestWalk(level: .bent, area: bentArea, start: Vec2(1.5, 1.5), guided: true)
        walk.walk(through: [Vec2(1.02, 1.5)])
        XCTAssertEqual(walk.frames.last?.compass, Vec2(-1, 0))
        walk.walk(through: [Vec2(1.05, 1.58)])
        XCTAssertEqual(walk.frames.last?.compass, Vec2(-1, 0))
    }

    func testWanderingHasNoGuide() {
        let frame = TestWalk(level: .bent, area: bentArea, mode: .wander, start: Vec2(0.5, 0.5), guided: true).frames[0]
        XCTAssertNil(frame.guide)
        XCTAssertFalse(frame.hintAvailable)
    }
}

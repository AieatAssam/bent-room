import BentAR
import BentWorld
import XCTest

final class SetupFlowTests: XCTestCase {
    /// Feeds `flow` positions every 10 cm along straight runs through `corners`,
    /// after the corner has been marked at the first point.
    private func walk(_ flow: inout SetupFlow, through corners: [Vec2]) {
        flow.markCorner(at: corners[0])
        for (a, b) in zip(corners, corners.dropFirst()) {
            let steps = Int(((b - a).length / 0.1).rounded())
            for k in 1...steps {
                flow.addSample(a + (b - a) * (Double(k) / Double(steps)))
            }
        }
    }

    func testBentInThreeMetreSpaceNeedsConfirmationBeforeReady() {
        var flow = SetupFlow(level: .bent)
        XCTAssertEqual(flow.state, .standAtCorner)
        walk(&flow, through: [Vec2(0, 0), Vec2(3, 0), Vec2(3, 3)])
        flow.finishWalk()

        guard case .confirmGrid(_, _, let shown) = flow.state else {
            return XCTFail("expected confirmGrid, got \(flow.state)")
        }
        XCTAssertEqual(shown, .bent)

        flow.confirmClear()
        guard case .ready(_, _, let level) = flow.state else {
            return XCTFail("expected ready, got \(flow.state)")
        }
        XCTAssertEqual(level, .bent)
    }

    func testConfirmClearDoesNothingOutsideConfirmGrid() {
        var flow = SetupFlow(level: .bent)
        flow.confirmClear()
        XCTAssertEqual(flow.state, .standAtCorner)

        walk(&flow, through: [Vec2(0, 0), Vec2(3, 0)])
        let walking = flow.state
        flow.confirmClear()
        XCTAssertEqual(flow.state, walking)

        var small = SetupFlow(level: .bent)
        walk(&small, through: [Vec2(0, 0), Vec2(2.2, 0), Vec2(2.2, 2.2)])
        small.finishWalk()
        let tooSmall = small.state
        small.confirmClear()
        XCTAssertEqual(small.state, tooSmall)
    }

    func testSmallSpaceOffersTheLevelsThatFitAndCanChooseOne() {
        var flow = SetupFlow(level: .bent)
        walk(&flow, through: [Vec2(0, 0), Vec2(2.2, 0), Vec2(2.2, 2.2)])
        flow.finishWalk()

        guard case .tooSmall(let available, _) = flow.state else {
            return XCTFail("expected tooSmall, got \(flow.state)")
        }
        XCTAssertEqual(available.map(\.level), [.loop, .flip])

        flow.choose(.loop)
        guard case .confirmGrid(_, _, let shown) = flow.state else {
            return XCTFail("expected confirmGrid, got \(flow.state)")
        }
        XCTAssertEqual(shown, .loop)
    }

    func testChoosingALevelThatDoesNotFitChangesNothing() {
        var flow = SetupFlow(level: .bent)
        walk(&flow, through: [Vec2(0, 0), Vec2(2.2, 0), Vec2(2.2, 2.2)])
        flow.finishWalk()
        let before = flow.state
        flow.choose(.bent)
        XCTAssertEqual(flow.state, before)
    }

    func testTheWalkingStateReportsEachSideOnItsOwn() {
        var flow = SetupFlow(level: .bent)
        walk(&flow, through: [Vec2(0, 0), Vec2(2.4, 0), Vec2(2.4, 1.1)])
        guard case .walkingEdge(let sides) = flow.state else {
            return XCTFail("expected walkingEdge, got \(flow.state)")
        }
        XCTAssertEqual(sides.count, 2)
        XCTAssertEqual(sides.first ?? -1, 2.4, accuracy: 0.05)
        XCTAssertEqual(sides.last ?? -1, 1.1, accuracy: 0.05)
    }

    func testTooSmallSpaceOffersNothing() {
        var flow = SetupFlow(level: .bent)
        walk(&flow, through: [Vec2(0, 0), Vec2(1.5, 0), Vec2(1.5, 1.5)])
        flow.finishWalk()

        guard case .tooSmall(let available, _) = flow.state else {
            return XCTFail("expected tooSmall, got \(flow.state)")
        }
        XCTAssertEqual(available, [])
    }

    func testSamplesAreIgnoredBeforeTheCornerIsMarked() {
        var flow = SetupFlow(level: .loop)
        flow.addSample(Vec2(1, 0))
        XCTAssertEqual(flow.state, .standAtCorner)
    }

    func testRestartReturnsToTheCorner() {
        var flow = SetupFlow(level: .bent)
        walk(&flow, through: [Vec2(0, 0), Vec2(3, 0), Vec2(3, 3)])
        flow.finishWalk()
        flow.confirmClear()
        flow.restart()
        XCTAssertEqual(flow.state, .standAtCorner)
    }
}

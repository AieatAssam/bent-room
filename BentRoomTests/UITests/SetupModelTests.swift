#if canImport(CoreVideo) && canImport(CoreGraphics)
import BentAR
import BentLevels
import BentUI
import BentWorld
import CoreGraphics
import XCTest

@MainActor
final class SetupModelTests: XCTestCase {
    func testTheGridIsInTheContentOnceTheWalkIsDrawn() async {
        let feed = FakeCameraFeed()
        let setup = makeSetup(feed: feed)
        let poses = squareWalk(side: 3)
        setup.receive(poses[0])
        setup.perform(.markCorner)
        for pose in poses.dropFirst() {
            setup.receive(pose)
        }
        setup.perform(.finishWalk)
        XCTAssertEqual(setup.screen.buttons.first?.action, .itsClear, "the grid is up for confirmation")
        XCTAssertNotNil(setup.content(viewportSize: CGSize(width: 390, height: 844)).floorGrid)
    }

    func testWhileTrackingIsNotReadyOnlyTheHoldUpLineShows() async {
        let feed = FakeCameraFeed()
        let setup = makeSetup(feed: feed)
        setup.receive(cameraPose(Vec2(0, 0), time: 0, tracking: .limited))
        XCTAssertNil(setup.screen.instruction, "no second instruction beside the hold-up line")
        XCTAssertEqual(setup.screen.problem, Words.holdUp)
        XCTAssertEqual(setup.screen.buttons.first?.enabled, false)
    }

    func testTheGridQuestionAndItsButtonsWaitForTrackingWhileNotReady() async {
        let feed = FakeCameraFeed()
        let setup = makeSetup(feed: feed)
        let poses = squareWalk(side: 3)
        setup.receive(poses[0])
        setup.perform(.markCorner)
        for pose in poses.dropFirst() {
            setup.receive(pose)
        }
        setup.perform(.finishWalk)
        setup.receive(cameraPose(Vec2(0, 0), time: 10, tracking: .limited))
        XCTAssertNil(setup.screen.instruction, "no grid question while tracking is not good")
        XCTAssertEqual(setup.screen.problem, Words.holdUp)
        XCTAssertTrue(setup.screen.buttons.isEmpty, "no It's clear and no Measure again before it is offered")
    }

    func testAKeptSpaceWhileRelocalisingShowsNoGridQuestionUntilMeasureAgainIsOffered() async throws {
        let feed = FakeCameraFeed()
        feed.horizontalPlanes = [floorPlane]
        var kept: KeptSpace?
        let first = SetupModel(level: .loop, feed: feed, startNewWorld: { feed.startNewWorld() }, dropSpace: {}) {
            _, _, _, space in kept = space
        }
        walkSquare(first)
        first.receive(cameraPose(Vec2(0, 3), time: 20))
        first.perform(.itsClear)
        let setup = SetupModel(level: .loop, kept: try XCTUnwrap(kept), feed: feed,
                               startNewWorld: { feed.startNewWorld() }, dropSpace: {}) { _, _, _, _ in }

        setup.receive(cameraPose(Vec2(0, 0), time: 0, tracking: .relocalising))
        XCTAssertNil(setup.screen.instruction, "the grid question waits for tracking")
        XCTAssertEqual(setup.screen.problem, Words.findOldView)
        XCTAssertTrue(setup.screen.buttons.isEmpty)

        setup.receive(cameraPose(Vec2(0, 0), time: 10, tracking: .relocalising))
        XCTAssertNil(setup.screen.instruction)
        XCTAssertEqual(setup.screen.buttons.map(\.action), [.measureAgain], "only Measure again, once offered")
    }

    /// A setup for Loop with no kept space. Its new world is the fake camera's, so the test can count them.
    private func makeSetup(level: LevelKind = .loop, feed: FakeCameraFeed) -> SetupModel {
        SetupModel(level: level, feed: feed, startNewWorld: { feed.startNewWorld() }, dropSpace: {}) { _, _, _, _ in }
    }

    private func walkSquare(_ setup: SetupModel, side: Double = 3) {
        let poses = squareWalk(side: side)
        setup.receive(poses[0])
        setup.perform(.markCorner)
        for pose in poses.dropFirst() {
            setup.receive(pose)
        }
        setup.perform(.finishWalk)
    }

    private func itsClear(_ setup: SetupModel) -> SetupModel.Screen.Button? {
        setup.screen.buttons.first { $0.action == .itsClear }
    }

    private let floorPlane = HorizontalPlane(height: 0, area: 4)

    func testNoFloorPlaneShowsThePointAtFloorLineAndDisablesItsClear() async {
        let feed = FakeCameraFeed()
        let setup = makeSetup(feed: feed)
        walkSquare(setup)
        XCTAssertEqual(setup.screen.instruction, Words.confirmQuestion)
        XCTAssertEqual(setup.screen.problem, Words.pointAtFloor)
        XCTAssertEqual(itsClear(setup)?.enabled, false)
    }

    func testAFoundFloorPlaneEnablesItsClearAndTakesTheLineAway() async {
        let feed = FakeCameraFeed()
        let setup = makeSetup(feed: feed)
        walkSquare(setup)
        feed.horizontalPlanes = [floorPlane]
        setup.receive(cameraPose(Vec2(0, 3), time: 20))
        XCTAssertNil(setup.screen.problem)
        XCTAssertEqual(itsClear(setup)?.enabled, true)
    }

    func testTheInstructionIsSaidOnceAndTheSideLengthsAreNot() async {
        let feed = FakeCameraFeed()
        feed.horizontalPlanes = [floorPlane]
        let setup = makeSetup(feed: feed)
        walkSquare(setup)
        XCTAssertTrue(setup.speech.contains(Words.confirmQuestion))
        setup.receive(cameraPose(Vec2(0, 3), time: 20))
        XCTAssertEqual(setup.speech, [], "the same question, frame after frame, is said once")
        XCTAssertFalse(setup.speech.contains { $0.hasSuffix(" m") }, "the live side lengths are never said")
    }

    func testTheSideLengthsShowWhileWalking() async {
        let feed = FakeCameraFeed()
        feed.horizontalPlanes = [floorPlane]
        let setup = makeSetup(feed: feed)
        let poses = squareWalk(side: 3)
        setup.receive(poses[0])
        setup.perform(.markCorner)
        // Walk the first side and a little way along the next, so the first side is a measured length.
        for pose in poses.prefix(while: { $0.planPosition.y <= 1 }) {
            setup.receive(pose)
        }
        XCTAssertEqual(setup.screen.detail, "3.0 m")
    }

    func testMeasureAgainAfterRelocalisingStartsANewWorldAndNeedsAFloorPlaneAgain() async {
        let feed = FakeCameraFeed()
        feed.horizontalPlanes = [floorPlane]
        let setup = makeSetup(feed: feed)
        walkSquare(setup)
        XCTAssertEqual(itsClear(setup)?.enabled, true)

        setup.receive(cameraPose(Vec2(0, 0), time: 0, tracking: .relocalising))
        XCTAssertEqual(setup.screen.problem, Words.findOldView, "the line says where to point the phone")
        setup.receive(cameraPose(Vec2(0, 0), time: 10, tracking: .relocalising))
        XCTAssertTrue(setup.screen.buttons.contains { $0.action == .measureAgain && $0.enabled })

        // ARKit forgets the planes of the old world when it starts a new one.
        feed.horizontalPlanes = []
        setup.perform(.measureAgain)
        XCTAssertEqual(feed.worldsStarted, 1, "the old world is replaced")
        walkSquare(setup)
        XCTAssertEqual(itsClear(setup)?.enabled, false, "the old floor is not kept")

        feed.horizontalPlanes = [floorPlane]
        setup.receive(cameraPose(Vec2(0, 3), time: 20))
        XCTAssertEqual(itsClear(setup)?.enabled, true)
    }
}
#endif

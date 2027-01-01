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
        let setup = SetupModel(level: .loop, feed: feed) { _, _, _ in }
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
        let setup = SetupModel(level: .loop, feed: feed) { _, _, _ in }
        setup.receive(cameraPose(Vec2(0, 0), time: 0, tracking: .limited))
        XCTAssertNil(setup.screen.instruction, "no second instruction beside the hold-up line")
        XCTAssertEqual(setup.screen.problem, Words.holdUp)
        XCTAssertEqual(setup.screen.buttons.first?.enabled, false)
    }

    func testTheGridQuestionStaysWhileTrackingIsNotReady() async {
        let feed = FakeCameraFeed()
        let setup = SetupModel(level: .loop, feed: feed) { _, _, _ in }
        let poses = squareWalk(side: 3)
        setup.receive(poses[0])
        setup.perform(.markCorner)
        for pose in poses.dropFirst() {
            setup.receive(pose)
        }
        setup.perform(.finishWalk)
        setup.receive(cameraPose(Vec2(0, 0), time: 10, tracking: .limited))
        XCTAssertEqual(setup.screen.instruction, Words.confirmQuestion)
        XCTAssertEqual(setup.screen.problem, Words.holdUp)
    }
}
#endif

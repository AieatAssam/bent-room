#if canImport(CoreVideo) && canImport(CoreGraphics)
import BentAR
import BentUI
import BentWorld
import CoreGraphics
import XCTest

@MainActor
final class MirrorHandsModelTests: XCTestCase {
    private let viewport = CGSize(width: 390, height: 844)

    func testTheMessageSaysTheTrackingIsBackAndTheFlipCanBeRequestedAgain() async {
        let feed = FakeCameraFeed()
        let mirror = MirrorHandsModel(feed: feed, startNewWorld: { feed.startNewWorld() })
        mirror.receive(cameraPose(Vec2(1, 1), time: 0))
        mirror.receive(cameraPose(Vec2(1, 1), time: 1.0 / 60, tracking: .lost(.limited)))
        XCTAssertEqual(mirror.message, Words.tracking(.limited))
        XCTAssertFalse(mirror.mirrorAgainEnabled, "no flip while tracking is lost")
        mirror.receive(cameraPose(Vec2(1, 1), time: 2.0 / 60))
        XCTAssertEqual(mirror.message, Words.mirrorHandsLostTracking, "tracking is back, so the line no longer says it is lost")
        XCTAssertTrue(mirror.offersAgain)
        XCTAssertTrue(mirror.mirrorAgainEnabled, "tapping now would flip the picture")
        mirror.mirrorAgain()
        XCTAssertTrue(mirror.flipped)
        XCTAssertEqual(mirror.message, Words.mirrorHandsStill)
    }

    func testAWalkDropsTheFlipWithItsReasonAndOffersItAgain() async {
        let mirror = MirrorHandsModel(feed: FakeCameraFeed(), startNewWorld: {})
        mirror.receive(cameraPose(Vec2(1, 1), time: 0))
        mirror.receive(cameraPose(Vec2(1.5, 1), time: 1.0 / 60))
        XCTAssertFalse(mirror.flipped)
        XCTAssertEqual(mirror.message, Words.mirrorHandsRestored)
        XCTAssertTrue(mirror.mirrorAgainEnabled)
    }

    func testTheContentIsMirroredOnlyWhileTheFlipIsOn() async {
        let feed = FakeCameraFeed()
        let mirror = MirrorHandsModel(feed: feed, startNewWorld: { feed.startNewWorld() })
        mirror.receive(cameraPose(Vec2(1, 1), time: 0))
        let flippedContent = mirror.content(viewportSize: viewport)
        XCTAssertTrue(flippedContent.backdropMirrored)
        XCTAssertNil(flippedContent.scene, "Mirror Hands draws no rooms")
        XCTAssertEqual(flippedContent.sceneOpacity, 0)
        mirror.receive(cameraPose(Vec2(1.5, 1), time: 1.0 / 60))
        XCTAssertFalse(mirror.content(viewportSize: viewport).backdropMirrored)
    }

    func testEachReasonForPoorTrackingIsSaidBeforeAndAfterTheFlip() async {
        for loss in TrackingLoss.allCases {
            let mirror = MirrorHandsModel(feed: FakeCameraFeed(), startNewWorld: {})
            XCTAssertEqual(mirror.message, Words.tracking(.starting))
            // There is no square to point back at here: a relocalising camera is given a new world.
            let words = Words.tracking(loss == .relocalising ? .starting : loss)
            mirror.receive(cameraPose(Vec2(1, 1), time: 0, tracking: .lost(loss)))
            XCTAssertEqual(mirror.message, words)
            mirror.receive(cameraPose(Vec2(1, 1), time: 1))
            mirror.receive(cameraPose(Vec2(1, 1), time: 2, tracking: .lost(loss)))
            XCTAssertEqual(mirror.message, words)
        }
    }

    func testARelocalisingCameraStartsANewWorldOnceAndTheFlipStillGoesOn() async {
        let feed = FakeCameraFeed()
        let mirror = MirrorHandsModel(feed: feed, startNewWorld: { feed.startNewWorld() })
        mirror.receive(cameraPose(Vec2(0, 0), time: 0))
        mirror.receive(cameraPose(Vec2(0, 0), time: 1, tracking: .lost(.relocalising)))
        mirror.receive(cameraPose(Vec2(0, 0), time: 2, tracking: .lost(.relocalising)))
        XCTAssertEqual(feed.worldsStarted, 1, "one new world for the whole relocalising")

        mirror.receive(cameraPose(Vec2(0, 0), time: 3))
        XCTAssertTrue(mirror.offersAgain, "the flip dropped on the loss and can be asked for again")
        mirror.receive(cameraPose(Vec2(0, 0), time: 4, tracking: .lost(.relocalising)))
        XCTAssertEqual(feed.worldsStarted, 2, "a later relocalising starts a new world again")
    }
}
#endif

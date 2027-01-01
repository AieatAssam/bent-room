import BentAR
import XCTest

final class RelocalisingWatchTests: XCTestCase {
    func testTenSecondsOfRelocalisingInPoseTimeOffersMeasureAgain() {
        var watch = RelocalisingWatch()
        XCTAssertFalse(watch.update(.relocalising, at: 5))
        XCTAssertFalse(watch.update(.relocalising, at: 14.9))
        XCTAssertTrue(watch.update(.relocalising, at: 15))
    }

    func testAnyBreakStartsTheCountAgain() {
        var watch = RelocalisingWatch()
        _ = watch.update(.relocalising, at: 0)
        XCTAssertFalse(watch.update(.limited, at: 20))
        XCTAssertFalse(watch.update(.relocalising, at: 20))
        XCTAssertFalse(watch.update(.relocalising, at: 29.9))
        XCTAssertTrue(watch.update(.relocalising, at: 30))
    }
}

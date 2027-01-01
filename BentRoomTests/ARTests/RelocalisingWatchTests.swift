import BentAR
import XCTest

final class RelocalisingWatchTests: XCTestCase {
    func testTenSecondsOfRelocalisingInPoseTimeOffersMeasureAgain() {
        var watch = RelocalisingWatch()
        XCTAssertFalse(watch.update(.lost(.relocalising), at: 5))
        XCTAssertFalse(watch.update(.lost(.relocalising), at: 14.9))
        XCTAssertTrue(watch.update(.lost(.relocalising), at: 15))
    }

    func testAnyBreakStartsTheCountAgain() {
        var watch = RelocalisingWatch()
        _ = watch.update(.lost(.relocalising), at: 0)
        XCTAssertFalse(watch.update(.lost(.limited), at: 20))
        XCTAssertFalse(watch.update(.lost(.relocalising), at: 20))
        XCTAssertFalse(watch.update(.lost(.relocalising), at: 29.9))
        XCTAssertTrue(watch.update(.lost(.relocalising), at: 30))
    }
}

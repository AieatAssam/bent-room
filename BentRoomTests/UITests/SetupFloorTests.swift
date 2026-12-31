import BentAR
import BentUI
import XCTest

final class SetupFloorTests: XCTestCase {
    func testWithNothingKnownTheFloorIsTheAssumedChestHeightBelowTheStart() {
        XCTAssertEqual(FloorEstimate().height, -1.4, accuracy: 1e-6)
    }

    func testAMarkedCornerSetsTheFloorFromTheHeightOfThePhone() {
        var floor = FloorEstimate()
        floor.markCorner(cameraHeight: 1.6)
        XCTAssertEqual(floor.height, 0.2, accuracy: 1e-6)
    }

    func testThePlaneInRangeBelowTheCameraIsTheFloor() {
        var floor = FloorEstimate()
        floor.update(planes: [HorizontalPlane(height: 0.1, area: 4)], cameraHeight: 1.5)
        XCTAssertEqual(floor.height, 0.1, accuracy: 1e-6)
    }

    func testTheLargestPlaneInRangeWins() {
        var floor = FloorEstimate()
        floor.update(planes: [HorizontalPlane(height: 0.5, area: 1),
                              HorizontalPlane(height: 0.1, area: 6),
                              HorizontalPlane(height: 0.3, area: 2)],
                     cameraHeight: 1.4)
        XCTAssertEqual(floor.height, 0.1, accuracy: 1e-6)
    }

    func testPlanesOutOfRangeAreIgnored() {
        var floor = FloorEstimate()
        floor.markCorner(cameraHeight: 1.4)
        // A table 0.5 m below the camera is nearer than the floor can be, and one 2.5 m below is too far.
        floor.update(planes: [HorizontalPlane(height: 0.9, area: 10), HorizontalPlane(height: -1.1, area: 10)],
                     cameraHeight: 1.4)
        XCTAssertEqual(floor.height, 0, accuracy: 1e-6)
    }
}

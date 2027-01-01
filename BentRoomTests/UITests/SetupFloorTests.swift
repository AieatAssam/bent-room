import BentAR
import BentUI
import XCTest

final class SetupFloorTests: XCTestCase {
    func testWithNoPlaneTheFloorIsTheAssumedHeightBelowThePhoneWhereverItGoes() {
        var floor = FloorEstimate()
        XCTAssertEqual(floor.height, -1.3, accuracy: 1e-6)
        floor.follow(cameraHeight: 2)
        XCTAssertEqual(floor.height, 0.7, accuracy: 1e-6)
    }

    func testAPlaneWinsOverTheGuess() {
        var floor = FloorEstimate()
        floor.update(planes: [HorizontalPlane(height: 0.1, area: 4)], cameraHeight: 1.5)
        floor.follow(cameraHeight: 2)
        XCTAssertEqual(floor.height, 0.1, accuracy: 1e-6)
    }

    func testThePlaneInRangeBelowTheCameraIsTheFloor() {
        var floor = FloorEstimate()
        floor.update(planes: [HorizontalPlane(height: 0.1, area: 4)], cameraHeight: 1.5)
        XCTAssertEqual(floor.height, 0.1, accuracy: 1e-6)
    }

    func testTheLowestPlaneOfUsefulSizeInRangeIsTheFloor() {
        var floor = FloorEstimate()
        floor.update(planes: [HorizontalPlane(height: 0.5, area: 1),
                              HorizontalPlane(height: 0.1, area: 6),
                              HorizontalPlane(height: 0.3, area: 2)],
                     cameraHeight: 1.4)
        XCTAssertEqual(floor.height, 0.1, accuracy: 1e-6)
    }

    func testPlanesOutOfRangeAreIgnored() {
        var floor = FloorEstimate()
        floor.follow(cameraHeight: 1.4)
        // A plane 0.3 m below the camera is nearer than the floor can be, and one 2.5 m below is too far.
        floor.update(planes: [HorizontalPlane(height: 1.1, area: 10), HorizontalPlane(height: -1.1, area: 10)],
                     cameraHeight: 1.4)
        XCTAssertEqual(floor.height, 0.1, accuracy: 1e-6, "the guess stays")
    }

    func testAPhoneHeldLowFindsTheTrueFloor() {
        // A phone 0.85 m up, held by a child or from a wheelchair.
        var floor = FloorEstimate()
        floor.follow(cameraHeight: 0.85)
        floor.update(planes: [HorizontalPlane(height: 0, area: 4)], cameraHeight: 0.85)
        XCTAssertEqual(floor.height, 0, accuracy: 1e-6)
    }

    func testABedBelowThePhoneDoesNotBeatAFloorOfUsefulSize() {
        // A 3 m² bed 0.9 m below the phone, and a 2 m² patch of floor 1.5 m below it.
        var floor = FloorEstimate()
        floor.update(planes: [HorizontalPlane(height: 0.5, area: 3), HorizontalPlane(height: -0.1, area: 2)],
                     cameraHeight: 1.4)
        XCTAssertEqual(floor.height, -0.1, accuracy: 1e-6)
    }

    func testPatchesSmallerThanUsefulAreIgnored() {
        // Both planes are under 0.5 m², so neither is the floor, however low it is.
        var floor = FloorEstimate()
        floor.update(planes: [HorizontalPlane(height: -0.3, area: 0.3), HorizontalPlane(height: 0.1, area: 0.2)],
                     cameraHeight: 1.4)
        XCTAssertEqual(floor.height, -1.3, accuracy: 1e-6)
    }
}

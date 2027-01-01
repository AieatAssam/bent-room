import BentAR
import BentWorld
import XCTest

final class PoseFrameTests: XCTestCase {
    func testPlanPositionIsXAndMinusZOfTheCameraTranslation() {
        let frame = PoseFrame(time: 0,
                              cameraToDevice: .translation(SIMD3(1.5, 1.2, -2.0)),
                              tracking: .normal)
        XCTAssertEqual(frame.planPosition.x, 1.5, accuracy: 1e-6)
        XCTAssertEqual(frame.planPosition.y, 2.0, accuracy: 1e-6)
    }

    func testHeightDoesNotAffectThePlanPosition() {
        let low = PoseFrame(time: 0, cameraToDevice: .translation(SIMD3(1, 0.2, 1)), tracking: .normal)
        let high = PoseFrame(time: 0, cameraToDevice: .translation(SIMD3(1, 1.8, 1)), tracking: .normal)
        XCTAssertEqual(low.planPosition, high.planPosition)
    }

    /// The height is the camera's height above the floor, so a floor found at 0.2 m lowers the camera's height by that much.
    func testSampleHeightIsTheCameraHeightAboveTheFloor() {
        let playFrame = PlayFrame(origin: .zero, axisU: Vec2(1, 0), axisV: Vec2(0, 1))
        let frame = PoseFrame(time: 0, cameraToDevice: .translation(SIMD3(1, 1.5, -1)), tracking: .normal)
        XCTAssertEqual(frame.sample(in: playFrame, floorHeight: 0.2).height, 1.3, accuracy: 1e-6)
        XCTAssertEqual(frame.sample(in: playFrame, floorHeight: 0).height, 1.5, accuracy: 1e-6)
    }

    /// The play area starts at (10, 5) and its axes are turned a quarter turn, so a plan point
    /// has to be both moved and rotated. Its plan point (11, 7) is 2 m along the turned u axis
    /// and 1 m back along v.
    func testSampleIsInPlayAreaCoordinatesThroughARotatedPlayFrame() throws {
        let playFrame = PlayFrame(origin: Vec2(10, 5), axisU: Vec2(0, 1), axisV: Vec2(-1, 0))
        let frame = PoseFrame.at(Vec2(11, 7), time: 3.25, tracking: .lost(.limited))

        let sample = frame.sample(in: playFrame, floorHeight: 0)

        XCTAssertEqual(sample.position.x, 2, accuracy: 1e-5)
        XCTAssertEqual(sample.position.y, -1, accuracy: 1e-5)
        XCTAssertEqual(sample.time, 3.25)
        XCTAssertEqual(sample.tracking, .lost(.limited))
        let back = playFrame.toWorld(sample.position)
        XCTAssertEqual(back.x, 11, accuracy: 1e-5)
        XCTAssertEqual(back.y, 7, accuracy: 1e-5)
    }
}

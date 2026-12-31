import BentAR
import BentLevels
import BentUI
import BentWorld
import XCTest

final class PlaySpaceTests: XCTestCase {
    /// A space whose axes are turned and shifted from the device's own, with its floor half a metre up.
    private let turned = PlaySpace(area: loopArea,
                                   frame: PlayFrame(origin: Vec2(5, -2), axisU: Vec2(0, 1), axisV: Vec2(-1, 0)),
                                   floorHeight: 0.5)

    func testCameraIsPlacedAtItsPlayAreaPositionAboveTheFloor() {
        // Play (1, 2) is the device plan point origin + axisU + 2 axisV = (3, -1).
        let camera = turned.cameraToPlay(cameraPose(Vec2(3, -1), time: 0, height: 1.9))
        assertVector(camera.transformPoint(.zero), SIMD3(1, 1.4, -2))
    }

    func testCameraToSceneIsCentredOnTheCell() {
        // The centre of cell (1, 0) is play (1.8, 0.6): that is the scene's origin.
        let scene = PlaySpace.scripted(area: loopArea)
        let camera = scene.cameraToScene(cameraPose(Vec2(1.8, 0.6), time: 0, height: 1.4), cell: GridCell(x: 1, y: 0))
        assertVector(camera.transformPoint(.zero), SIMD3(0, 1.4, 0))
        // A point 0.5 m east of the cell centre is 0.5 m along the scene's x axis.
        let east = scene.cameraToScene(cameraPose(Vec2(2.3, 0.6), time: 0, height: 1.4), cell: GridCell(x: 1, y: 0))
        assertVector(east.transformPoint(.zero), SIMD3(0.5, 1.4, 0))
    }

    func testHeadingFollowsTheWayThePhoneFaces() {
        let scene = PlaySpace.scripted(area: loopArea)
        for yaw in stride(from: 0.0, through: 2 * Double.pi, by: Double.pi / 4) {
            let phone = cameraPose(Vec2(1, 1), time: 0, heading: yaw)
            let heading = scene.heading(phone)
            XCTAssertEqual(heading.x, cos(yaw), accuracy: 1e-5, "yaw \(yaw)")
            XCTAssertEqual(heading.y, sin(yaw), accuracy: 1e-5, "yaw \(yaw)")
        }
    }

    func testHeadingIsInPlayCoordinatesOfARotatedSpace() {
        // Facing plan north in device coordinates, with play x along device north, the play heading is +x.
        let rotated = PlaySpace(area: loopArea,
                                frame: PlayFrame(origin: .zero, axisU: Vec2(0, 1), axisV: Vec2(-1, 0)),
                                floorHeight: 0)
        let heading = rotated.heading(cameraPose(Vec2(1, 1), time: 0, heading: .pi / 2))
        XCTAssertEqual(heading.x, 1, accuracy: 1e-5)
        XCTAssertEqual(heading.y, 0, accuracy: 1e-5)
    }

    func testHeadingStaysAUnitDirectionAsThePhoneTipsUpAndDown() {
        let scene = PlaySpace.scripted(area: loopArea)
        for tilt in stride(from: -Double.pi / 2, through: Double.pi / 2, by: Double.pi / 90) {
            let camera = Mat4.translation(SIMD3(1, 1.4, -1)) * Mat4.rotationX(Float(tilt))
            let phone = PoseFrame(time: 0, cameraToDevice: camera, tracking: .normal)
            let heading = scene.heading(phone)
            XCTAssertFalse(heading.x.isNaN || heading.y.isNaN, "tilt \(tilt)")
            XCTAssertEqual(heading.length, 1, accuracy: 1e-9, "tilt \(tilt)")
            // The phone faces north throughout, so the heading must not swing round as it tips.
            XCTAssertEqual(heading.y, 1, accuracy: 1e-5, "tilt \(tilt): the heading turned")
        }
    }
}

import BentAR
import BentWorld
import XCTest

/// The sensor inputs below are written from the wording of `ARCamera.transform`, not by
/// inverting `CameraOrientation`, so that the test checks the rotation against ARKit's convention.
final class CameraOrientationTests: XCTestCase {
    private func column(_ x: Float, _ y: Float, _ z: Float) -> SIMD4<Float> { SIMD4(x, y, z, 0) }

    /// A phone held upright in portrait, facing −z. ARKit's x points down, towards Home, and
    /// its y points right. The result should be the identity: right +x, up +y, back +z.
    func testUprightPhoneFacingForwardGivesIdentityWithUpAlongPlusY() {
        let sensor = Mat4(columns: column(0, -1, 0), column(1, 0, 0), column(0, 0, 1),
                          SIMD4(0, 1.5, 0, 1))
        let upright = CameraOrientation.portrait(fromARKit: sensor)

        XCTAssertEqual(upright.columns[1], SIMD4(0, 1, 0, 0), "camera up must be world +y")
        assertMatrix(upright, Mat4(columns: column(1, 0, 0), column(0, 1, 0), column(0, 0, 1),
                                   SIMD4(0, 1.5, 0, 1)))
    }

    /// The same upright phone, turned to face −x. Only the heading changes, so up is still +y
    /// and the right-hand side turns with it.
    func testUprightPhoneFacingWestKeepsUpAsPlusYAndTurnsRightWithHeading() {
        let sensor = Mat4(columns: column(0, -1, 0), column(0, 0, -1), column(1, 0, 0),
                          SIMD4(2, 1.5, -3, 1))
        let upright = CameraOrientation.portrait(fromARKit: sensor)

        assertMatrix(upright, Mat4(columns: column(0, 0, -1), column(0, 1, 0), column(1, 0, 0),
                                   SIMD4(2, 1.5, -3, 1)))
    }

    /// Upright in portrait but tipped back 30 degrees, looking up. The camera's up leans
    /// back with the phone, and the turn still applies about the camera's own z axis.
    func testPitchedPhoneKeepsItsTiltAndTranslationAfterTheTurn() {
        let cos30: Float = 0.8660254
        let sin30: Float = 0.5
        let sensor = Mat4(columns: column(0, -cos30, -sin30), column(1, 0, 0),
                          column(0, -sin30, cos30), SIMD4(0, 1.5, 0, 1))
        let upright = CameraOrientation.portrait(fromARKit: sensor)

        assertMatrix(upright, Mat4(columns: column(1, 0, 0), column(0, cos30, sin30),
                                   column(0, -sin30, cos30), SIMD4(0, 1.5, 0, 1)))
    }

    /// A lens that is off centre keeps its picture, and depth runs from 0 to 1 whatever range the
    /// lens matrix used.
    func testTheProjectionKeepsTheLensAndPutsDepthBetweenZeroAndOne() {
        let near: Float = 0.01
        let far: Float = 30
        // The same lens with depth from −1 to 1, as OpenGL has it.
        let lens = Mat4(columns: SIMD4(3.1, 0, 0, 0), SIMD4(0, 1.6, 0, 0),
                        SIMD4(0.02, -0.03, -(far + near) / (far - near), -1),
                        SIMD4(0, 0, -2 * far * near / (far - near), 0))
        let projection = CameraOrientation.projection(lens: lens, near: near, far: far)
        for (distance, depth) in [(near, Float(0)), (far, Float(1))] {
            let point = SIMD4<Float>(0.1 * distance, 0.2 * distance, -distance, 1)
            let expected = lens * point
            let clip = projection * point
            XCTAssertEqual(clip.x / clip.w, expected.x / expected.w, accuracy: 1e-5)
            XCTAssertEqual(clip.y / clip.w, expected.y / expected.w, accuracy: 1e-5)
            XCTAssertEqual(clip.z / clip.w, depth, accuracy: 1e-5)
        }
    }
}

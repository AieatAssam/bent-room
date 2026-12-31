import BentWorld

/// Turns the camera pose that ARKit reports into the pose of a camera held upright in
/// portrait. The play area and the live view both work in that pose.
///
/// ARKit's camera axes are fixed to the sensor. The `ARCamera.transform` header says
/// x runs along the long axis from the front camera towards the Home button, y is up
/// when the device is in landscape left, and z points out of the screen. Held upright
/// in portrait, the phone is turned 90 degrees clockwise (seen from the screen side).
/// That makes the portrait camera's right ARKit's +y, its up ARKit's −x, and its back
/// ARKit's +z. ARKit's own view rotation for portrait is also 90 degrees.
public enum CameraOrientation {
    /// The portrait camera's axes, written as columns in ARKit camera coordinates. This is
    /// an anticlockwise quarter turn about the camera's z axis.
    static let portraitFromSensor = Mat4(columns: SIMD4(0, 1, 0, 0), SIMD4(-1, 0, 0, 0),
                                         SIMD4(0, 0, 1, 0), SIMD4(0, 0, 0, 1))

    /// The portrait camera pose for an ARKit camera transform. The turn is about the
    /// camera's own axes, so it is applied on the right: `transform * turn`. Applying it on
    /// the left would turn the whole pose about the world axes instead.
    public static func portrait(fromARKit transform: Mat4) -> Mat4 {
        transform * portraitFromSensor
    }

    /// The camera's own lens, taken from `lens`, with depth from 0 at `near` to 1 at `far`. Only
    /// the sideways and upwards parts of `lens` are kept, because ARKit's headers do not say
    /// which depth range its matrix uses.
    public static func projection(lens: Mat4, near: Float, far: Float) -> Mat4 {
        let depth = Mat4.perspective(verticalFieldOfView: .pi / 2, aspect: 1, near: near, far: far)
        return Mat4(columns: SIMD4(lens.columns[0].x, lens.columns[0].y, 0, 0),
                    SIMD4(lens.columns[1].x, lens.columns[1].y, 0, 0),
                    SIMD4(lens.columns[2].x, lens.columns[2].y, depth.columns[2].z, depth.columns[2].w),
                    SIMD4(0, 0, depth.columns[3].z, 0))
    }
}

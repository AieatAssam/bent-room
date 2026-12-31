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
}

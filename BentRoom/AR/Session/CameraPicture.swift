import BentWorld
import Foundation

/// What a picture shows of the camera's image, worked out from ARKit's numbers. Used to check that the picture
/// is not enlarged, which cannot be seen without a camera.
public enum CameraPicture {
    /// The share of the image's width and height that a view shows. `a`, `b`, `c` and `d` are the linear part of
    /// ARKit's display transform, which maps the image's unit square to the view's.
    public static func shownShare(a: Double, b: Double, c: Double, d: Double) -> (width: Double, height: Double) {
        let determinant = a * d - b * c
        guard determinant != 0 else { return (0, 0) }
        // The view's unit square, taken back to the image, is a rectangle with these sides.
        return ((abs(d) + abs(c)) / abs(determinant), (abs(b) + abs(a)) / abs(determinant))
    }

    /// The angle seen across `length` pixels with a focal length of `focal` pixels, in degrees.
    public static func fieldOfView(length: Double, focal: Double) -> Double {
        2 * atan(length / (2 * focal)) * 180 / .pi
    }

    /// The angles that a projection shows across and up the view, in degrees.
    public static func fieldOfView(projection: Mat4) -> (across: Double, up: Double) {
        func angle(_ scale: Float) -> Double { 2 * atan(1 / Double(abs(scale))) * 180 / .pi }
        return (angle(projection.columns[0].x), angle(projection.columns[1].y))
    }
}

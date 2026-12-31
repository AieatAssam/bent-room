import Foundation

/// Vector helpers for `SIMD3<Float>`. The Apple `simd` module is not available on Linux,
/// so the geometry folder writes the few operations it needs itself.
enum CardMath {
    static func dot(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Float {
        a.x * b.x + a.y * b.y + a.z * b.z
    }

    static func cross(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> SIMD3<Float> {
        SIMD3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
    }

    static func length(_ a: SIMD3<Float>) -> Float {
        dot(a, a).squareRoot()
    }

    /// The unit vector along `a`. `a` must not be zero.
    static func normalized(_ a: SIMD3<Float>) -> SIMD3<Float> {
        a / length(a)
    }

    /// Unit vectors of a box's local x and z axes once it is turned by `yaw` about the
    /// vertical axis. Its local y axis is always vertical. Matches `Mat4.rotationY`.
    static func yawAxes(_ yaw: Float) -> (x: SIMD3<Float>, z: SIMD3<Float>) {
        let c = Float(cos(Double(yaw)))
        let s = Float(sin(Double(yaw)))
        return (SIMD3(c, 0, -s), SIMD3(s, 0, c))
    }
}

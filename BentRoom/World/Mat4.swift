import Foundation

/// A 4x4 matrix of Floats in column-major order, acting on column vectors.
public struct Mat4: Hashable, Sendable {
    public var columns: [SIMD4<Float>]

    public init(columns c0: SIMD4<Float>, _ c1: SIMD4<Float>, _ c2: SIMD4<Float>, _ c3: SIMD4<Float>) {
        columns = [c0, c1, c2, c3]
    }

    public static let identity = Mat4(columns: SIMD4(1, 0, 0, 0), SIMD4(0, 1, 0, 0),
                                      SIMD4(0, 0, 1, 0), SIMD4(0, 0, 0, 1))

    public static func * (m: Mat4, v: SIMD4<Float>) -> SIMD4<Float> {
        m.columns[0] * v.x + m.columns[1] * v.y + m.columns[2] * v.z + m.columns[3] * v.w
    }

    public static func * (a: Mat4, b: Mat4) -> Mat4 {
        Mat4(columns: a * b.columns[0], a * b.columns[1], a * b.columns[2], a * b.columns[3])
    }

    /// Transforms a point (w = 1) and drops w. Only valid for affine matrices.
    public func transformPoint(_ p: SIMD3<Float>) -> SIMD3<Float> {
        let r = self * SIMD4(p.x, p.y, p.z, 1)
        return SIMD3(r.x, r.y, r.z)
    }
}

public extension Mat4 {
    static func translation(_ t: SIMD3<Float>) -> Mat4 {
        Mat4(columns: SIMD4(1, 0, 0, 0), SIMD4(0, 1, 0, 0), SIMD4(0, 0, 1, 0), SIMD4(t.x, t.y, t.z, 1))
    }

    static func scale(_ s: SIMD3<Float>) -> Mat4 {
        Mat4(columns: SIMD4(s.x, 0, 0, 0), SIMD4(0, s.y, 0, 0), SIMD4(0, 0, s.z, 0), SIMD4(0, 0, 0, 1))
    }

    /// Rotation about the vertical (y) axis. Positive angles turn anticlockwise seen from
    /// above, which matches anticlockwise in plan view.
    static func rotationY(_ radians: Float) -> Mat4 {
        let c = Float(cos(Double(radians)))
        let s = Float(sin(Double(radians)))
        return Mat4(columns: SIMD4(c, 0, -s, 0), SIMD4(0, 1, 0, 0), SIMD4(s, 0, c, 0), SIMD4(0, 0, 0, 1))
    }

    /// Rotation about the x axis. Positive angles tilt the −z (forward) direction upwards.
    static func rotationX(_ radians: Float) -> Mat4 {
        let c = Float(cos(Double(radians)))
        let s = Float(sin(Double(radians)))
        return Mat4(columns: SIMD4(1, 0, 0, 0), SIMD4(0, c, s, 0), SIMD4(0, -s, c, 0), SIMD4(0, 0, 0, 1))
    }

    /// Perspective projection for a camera looking down −z, mapping depth to 0 (near) to 1 (far).
    static func perspective(verticalFieldOfView fovY: Float, aspect: Float, near: Float, far: Float) -> Mat4 {
        let f = 1 / Float(tan(Double(fovY) / 2))
        return Mat4(columns: SIMD4(f / aspect, 0, 0, 0),
                    SIMD4(0, f, 0, 0),
                    SIMD4(0, 0, far / (near - far), -1),
                    SIMD4(0, 0, near * far / (near - far), 0))
    }

    /// The 3D transform for a plan-view symmetry: plan (x, y) is 3D (x, height, −y).
    init(_ d4: D4) {
        let east = d4.apply(Vec2(1, 0))
        let north = d4.apply(Vec2(0, 1))
        // Plan east is +x and plan north is −z, so the image of +z is minus the image of north.
        self.init(columns: SIMD4(Float(east.x), 0, Float(-east.y), 0),
                  SIMD4(0, 1, 0, 0),
                  SIMD4(Float(-north.x), 0, Float(north.y), 0),
                  SIMD4(0, 0, 0, 1))
    }

    /// The inverse, by cofactor expansion. The matrix must be invertible.
    var inverse: Mat4 {
        var m = [Float](repeating: 0, count: 16)
        for c in 0..<4 { for r in 0..<4 { m[c * 4 + r] = columns[c][r] } }
        var inv = [Float](repeating: 0, count: 16)
        inv[0] = m[5] * m[10] * m[15] - m[5] * m[11] * m[14] - m[9] * m[6] * m[15] + m[9] * m[7] * m[14] + m[13] * m[6] * m[11] - m[13] * m[7] * m[10]
        inv[4] = -m[4] * m[10] * m[15] + m[4] * m[11] * m[14] + m[8] * m[6] * m[15] - m[8] * m[7] * m[14] - m[12] * m[6] * m[11] + m[12] * m[7] * m[10]
        inv[8] = m[4] * m[9] * m[15] - m[4] * m[11] * m[13] - m[8] * m[5] * m[15] + m[8] * m[7] * m[13] + m[12] * m[5] * m[11] - m[12] * m[7] * m[9]
        inv[12] = -m[4] * m[9] * m[14] + m[4] * m[10] * m[13] + m[8] * m[5] * m[14] - m[8] * m[6] * m[13] - m[12] * m[5] * m[10] + m[12] * m[6] * m[9]
        inv[1] = -m[1] * m[10] * m[15] + m[1] * m[11] * m[14] + m[9] * m[2] * m[15] - m[9] * m[3] * m[14] - m[13] * m[2] * m[11] + m[13] * m[3] * m[10]
        inv[5] = m[0] * m[10] * m[15] - m[0] * m[11] * m[14] - m[8] * m[2] * m[15] + m[8] * m[3] * m[14] + m[12] * m[2] * m[11] - m[12] * m[3] * m[10]
        inv[9] = -m[0] * m[9] * m[15] + m[0] * m[11] * m[13] + m[8] * m[1] * m[15] - m[8] * m[3] * m[13] - m[12] * m[1] * m[11] + m[12] * m[3] * m[9]
        inv[13] = m[0] * m[9] * m[14] - m[0] * m[10] * m[13] - m[8] * m[1] * m[14] + m[8] * m[2] * m[13] + m[12] * m[1] * m[10] - m[12] * m[2] * m[9]
        inv[2] = m[1] * m[6] * m[15] - m[1] * m[7] * m[14] - m[5] * m[2] * m[15] + m[5] * m[3] * m[14] + m[13] * m[2] * m[7] - m[13] * m[3] * m[6]
        inv[6] = -m[0] * m[6] * m[15] + m[0] * m[7] * m[14] + m[4] * m[2] * m[15] - m[4] * m[3] * m[14] - m[12] * m[2] * m[7] + m[12] * m[3] * m[6]
        inv[10] = m[0] * m[5] * m[15] - m[0] * m[7] * m[13] - m[4] * m[1] * m[15] + m[4] * m[3] * m[13] + m[12] * m[1] * m[7] - m[12] * m[3] * m[5]
        inv[14] = -m[0] * m[5] * m[14] + m[0] * m[6] * m[13] + m[4] * m[1] * m[14] - m[4] * m[2] * m[13] - m[12] * m[1] * m[6] + m[12] * m[2] * m[5]
        inv[3] = -m[1] * m[6] * m[11] + m[1] * m[7] * m[10] + m[5] * m[2] * m[11] - m[5] * m[3] * m[10] - m[9] * m[2] * m[7] + m[9] * m[3] * m[6]
        inv[7] = m[0] * m[6] * m[11] - m[0] * m[7] * m[10] - m[4] * m[2] * m[11] + m[4] * m[3] * m[10] + m[8] * m[2] * m[7] - m[8] * m[3] * m[6]
        inv[11] = -m[0] * m[5] * m[11] + m[0] * m[7] * m[9] + m[4] * m[1] * m[11] - m[4] * m[3] * m[9] - m[8] * m[1] * m[7] + m[8] * m[3] * m[5]
        inv[15] = m[0] * m[5] * m[10] - m[0] * m[6] * m[9] - m[4] * m[1] * m[10] + m[4] * m[2] * m[9] + m[8] * m[1] * m[6] - m[8] * m[2] * m[5]
        let det = m[0] * inv[0] + m[1] * inv[4] + m[2] * inv[8] + m[3] * inv[12]
        let scale = 1 / det
        func column(_ c: Int) -> SIMD4<Float> {
            SIMD4(inv[c * 4], inv[c * 4 + 1], inv[c * 4 + 2], inv[c * 4 + 3]) * scale
        }
        return Mat4(columns: column(0), column(1), column(2), column(3))
    }
}

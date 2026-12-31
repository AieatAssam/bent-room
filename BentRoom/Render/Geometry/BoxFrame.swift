import Foundation

/// A card box prepared for fast ray tests. The baker tests millions of rays, so the box's
/// turn is stored as a cosine and sine and the arithmetic is done on plain Floats.
struct BoxFrame: Sendable {
    let centre: SIMD3<Float>
    let halfSize: SIMD3<Float>
    let cosYaw: Float
    let sinYaw: Float
    /// Radius of the sphere that contains the box, used to skip boxes too far to matter.
    let radius: Float

    init(_ piece: CardPiece) {
        centre = piece.centre
        halfSize = piece.halfSize
        cosYaw = Float(cos(Double(piece.yaw)))
        sinYaw = Float(sin(Double(piece.yaw)))
        radius = CardMath.length(piece.halfSize)
    }

    /// Whether the box could be within `reach` of `origin`.
    func mayReach(origin: SIMD3<Float>, reach: Float) -> Bool {
        let d = centre - origin
        let limit = reach + radius
        return CardMath.dot(d, d) <= limit * limit
    }

    /// The ray parameter `t` at which `origin + t * direction` first meets the box's surface,
    /// taking the nearest t > 0. If the origin is inside the box, the exit point is returned.
    /// `direction` need not be unit length: `t` is then in units of `direction`.
    func hit(origin: SIMD3<Float>, direction: SIMD3<Float>) -> Float? {
        let ox0 = origin.x - centre.x
        let oz0 = origin.z - centre.z
        let ox = cosYaw * ox0 - sinYaw * oz0
        let oz = sinYaw * ox0 + cosYaw * oz0
        let oy = origin.y - centre.y
        let dx = cosYaw * direction.x - sinYaw * direction.z
        let dz = sinYaw * direction.x + cosYaw * direction.z
        let dy = direction.y

        var tNear = -Float.infinity
        var tFar = Float.infinity
        guard BoxFrame.clip(ox, dx, halfSize.x, &tNear, &tFar),
              BoxFrame.clip(oy, dy, halfSize.y, &tNear, &tFar),
              BoxFrame.clip(oz, dz, halfSize.z, &tNear, &tFar) else { return nil }
        if tNear > 0 { return tNear }
        if tFar > 0 { return tFar }
        return nil
    }

    /// Narrows the interval [tNear, tFar] to the part where one axis lies within its slab.
    /// Returns false when nothing is left.
    private static func clip(_ o: Float, _ d: Float, _ h: Float, _ tNear: inout Float, _ tFar: inout Float) -> Bool {
        if abs(d) < 1e-12 { return abs(o) <= h }
        var t1 = (-h - o) / d
        var t2 = (h - o) / d
        if t1 > t2 { swap(&t1, &t2) }
        tNear = max(tNear, t1)
        tFar = min(tFar, t2)
        return tNear <= tFar
    }
}

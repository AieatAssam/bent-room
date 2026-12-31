import BentWorld

public extension Mat4 {
    /// The 3D model matrix that draws a room at `placement`.
    init(_ placement: Placement) {
        self = .translation(SIMD3(Float(placement.offset.x), 0, Float(-placement.offset.y))) * Mat4(placement.transform)
    }
}

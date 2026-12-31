import BentWorld

/// The clear rectangle the player walked round, in device plan coordinates (metres,
/// x east, y north). The AR layer maps ARKit's (x, z) to plan (x, -z).
public struct MeasuredSpace: Equatable, Sendable {
    /// Where the player stood first, which is one corner of the rectangle.
    public var corner: Vec2
    /// Unit vector along the first side walked. The frame is not mirrored:
    /// `axisU.cross(axisV)` is positive.
    public var axisU: Vec2
    /// Unit vector along the second side, perpendicular to `axisU`.
    public var axisV: Vec2
    /// Length of the rectangle along `axisU`.
    public var width: Double
    /// Length of the rectangle along `axisV`.
    public var depth: Double

    public init(corner: Vec2, axisU: Vec2, axisV: Vec2, width: Double, depth: Double) {
        self.corner = corner
        self.axisU = axisU
        self.axisV = axisV
        self.width = width
        self.depth = depth
    }
}

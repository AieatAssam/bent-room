import BentWorld

/// A level's square on the real ground, in device plan coordinates (metres, x east, y north).
/// The AR layer maps ARKit's (x, z) to plan (x, -z).
public struct PlacedSquare: Equatable, Sendable {
    /// The corner at the near left, as the player sees the square when placing it.
    public let corner: Vec2
    /// Unit vector from the near edge to the far one: the way the player faced.
    public let axisV: Vec2
    /// The length of each edge.
    public let side: Double

    /// Unit vector along the near edge, to the player's right. The frame is not mirrored:
    /// `axisU.cross(axisV)` is positive.
    public var axisU: Vec2 { Vec2(axisV.y, -axisV.x) }

    /// The square in front of a player who stands at the middle of its near edge, facing `heading`, a unit vector.
    public init(nearEdgeMiddle: Vec2, heading: Vec2, side: Double) {
        axisV = heading
        self.side = side
        corner = nearEdgeMiddle - Vec2(heading.y, -heading.x) * (side / 2)
    }
}

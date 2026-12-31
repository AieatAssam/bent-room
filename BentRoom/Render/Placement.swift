import BentWorld

/// Where a room is drawn, in plan view: a point `p` in the room's own coordinates
/// appears at `offset + transform.apply(p)` in the coordinates of the room the
/// player is standing in.
public struct Placement: Hashable, Sendable {
    public let transform: D4
    public let offset: Vec2

    public init(transform: D4, offset: Vec2) {
        self.transform = transform
        self.offset = offset
    }

    /// The room the player is standing in.
    public static let identity = Placement(transform: .identity, offset: .zero)

    public func apply(_ point: Vec2) -> Vec2 {
        offset + transform.apply(point)
    }

    /// The placement of the room reached through `edge` of this one.
    public func stepped(through edge: Edge, join: Join, roomSize: Double) -> Placement {
        Placement(transform: transform.composed(with: join.transform),
                  offset: offset + transform.apply(edge.direction) * roomSize)
    }
}

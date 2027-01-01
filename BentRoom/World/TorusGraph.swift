/// The loop level: a single room whose east edge leads back to its west edge,
/// and whose north edge leads back to its south edge (a torus).
public struct TorusGraph: RoomGraph {
    public let start = RoomID(0)
    public let roomCount = 1

    public init() {}

    /// Every edge joins back to the same room with no turn and no mirror.
    public func neighbour(of room: RoomID, through edge: Edge) -> Join? {
        Join(room: start, transform: .identity)
    }
}

/// The flip level: a single room whose north and south edges join as on a torus,
/// but whose east and west edges join with a mirror (a Klein bottle).
///
/// Crossing an east or west door reverses the room's north and south sides.
public struct KleinGraph: RoomGraph {
    /// The east/west join: no turn, but north and south are swapped.
    static let mirroredJoin = D4(quarterTurns: 0, mirrored: true)

    public let start = RoomID(0)
    public let roomCount = 1

    public init() {}

    public func neighbour(of room: RoomID, through edge: Edge) -> Join? {
        switch edge {
        case .east, .west: Join(room: start, transform: KleinGraph.mirroredJoin)
        case .north, .south: Join(room: start, transform: .identity)
        }
    }
}

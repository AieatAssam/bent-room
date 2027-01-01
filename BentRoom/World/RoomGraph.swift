/// Identifies one virtual room within a `RoomGraph`.
public struct RoomID: Hashable, Sendable, Comparable {
    public let index: Int
    public init(_ index: Int) { self.index = index }
    public static func < (a: RoomID, b: RoomID) -> Bool { a.index < b.index }
}

/// What lies through a doorway.
///
/// Every room has its own flat coordinates with the origin at its centre.
/// If room A's `edge` leads to `room` B, then a point `p` in B's coordinates
/// sits at `edge.direction * roomSize + transform.apply(p)` in A's coordinates.
public struct Join: Hashable, Sendable {
    public let room: RoomID
    public let transform: D4

    public init(room: RoomID, transform: D4) {
        self.room = room
        self.transform = transform
    }

    public var quarterTurns: Int { transform.quarterTurns }
    public var mirrored: Bool { transform.mirrored }
}

/// A world of square rooms joined edge to edge.
public protocol RoomGraph: Sendable {
    var start: RoomID { get }
    var roomCount: Int { get }
    /// The room through `edge`, or nil where the door is shut.
    func neighbour(of room: RoomID, through edge: Edge) -> Join?
}

public extension RoomGraph {
    /// The edge of the neighbouring room that leads back through the same doorway.
    func returnEdge(for join: Join, enteredThrough edge: Edge) -> Edge {
        join.transform.inverse.apply(edge.opposite)
    }

    /// The fewest doorways from `room` to each room it can reach through open doors.
    func roomDistances(from room: RoomID) -> [RoomID: Int] {
        var distances: [RoomID: Int] = [room: 0]
        var frontier = [room]
        var depth = 0
        while !frontier.isEmpty {
            depth += 1
            var next: [RoomID] = []
            for current in frontier {
                for edge in Edge.allCases {
                    guard let join = neighbour(of: current, through: edge), distances[join.room] == nil else {
                        continue
                    }
                    distances[join.room] = depth
                    next.append(join.room)
                }
            }
            frontier = next
        }
        return distances
    }
}

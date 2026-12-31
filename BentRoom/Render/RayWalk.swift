import BentWorld

/// One room a ray passes through, with where it is drawn and how many doorways were crossed.
public struct RayStop: Hashable, Sendable {
    public let room: RoomID
    /// Where the room is drawn, in the coordinates of the room the eye is in.
    public let placement: Placement
    /// Doorways crossed from the eye's room. The eye's own room is depth 0.
    public let depth: Int
}

/// A slow, brute-force reference for `Visibility`. It follows one straight ray through
/// doorways, one room at a time, and shares no geometry with `Wedge`.
public enum RayWalk {
    /// The rooms a ray from `eye` in `direction` passes through, starting in `room`.
    ///
    /// The first stop is the eye's own room at depth 0, with the identity placement. Each
    /// later stop is a room entered through an open doorway that the ray passes through
    /// strictly inside its opening, with no more than `depthLimit` doorways crossed.
    public static func rooms(from eye: Vec2, direction: Vec2, in room: RoomID, graph: some RoomGraph,
                             layout: RoomLayout, depthLimit: Int) -> [RayStop] {
        var stops = [RayStop(room: room, placement: .identity, depth: 0)]
        var current = room
        var placement = Placement.identity
        // The ray's start and heading, in the current room's own coordinates.
        var origin = eye
        var heading = direction
        var depth = 0

        while depth < depthLimit {
            guard let exit = exitSide(from: origin, heading: heading, halfRoom: layout.halfRoom),
                  isInsideOpening(exit, origin: origin, heading: heading, halfDoorway: layout.halfDoorway),
                  let join = graph.neighbour(of: current, through: exit.edge) else {
                break
            }
            // Re-express the ray in the neighbour's coordinates. A point p in the neighbour is
            // at `exit.edge.direction * roomSize + join.transform.apply(p)` in the current room,
            // so p is the inverse turn applied to the offset from the neighbour's centre.
            let hit = origin + heading * exit.distance
            let inverse = join.transform.inverse
            origin = inverse.apply(hit - exit.edge.direction * layout.roomSize)
            heading = inverse.apply(heading)

            placement = placement.stepped(through: exit.edge, join: join, roomSize: layout.roomSize)
            current = join.room
            depth += 1
            stops.append(RayStop(room: current, placement: placement, depth: depth))
        }
        return stops
    }

    /// The side of the room's square that a ray leaves through, and how far along the ray that is.
    /// Only sides the ray is moving towards are considered, so a ray that has just entered
    /// through one side does not leave through it again.
    private static func exitSide(from origin: Vec2, heading: Vec2,
                                 halfRoom: Double) -> (edge: Edge, distance: Double)? {
        var candidates: [(edge: Edge, distance: Double)] = []
        if heading.x > 0 { candidates.append((.east, (halfRoom - origin.x) / heading.x)) }
        if heading.x < 0 { candidates.append((.west, (-halfRoom - origin.x) / heading.x)) }
        if heading.y > 0 { candidates.append((.north, (halfRoom - origin.y) / heading.y)) }
        if heading.y < 0 { candidates.append((.south, (-halfRoom - origin.y) / heading.y)) }
        return candidates.min { $0.distance < $1.distance }
    }

    /// Whether the exit point lies strictly inside the doorway opening of its side, rather than
    /// on the wall or at a corner.
    private static func isInsideOpening(_ exit: (edge: Edge, distance: Double), origin: Vec2,
                                        heading: Vec2, halfDoorway: Double) -> Bool {
        let hit = origin + heading * exit.distance
        // Along an east or west side the opening runs in y, along a north or south side in x.
        let along = (exit.edge == .east || exit.edge == .west) ? hit.y : hit.x
        return abs(along) < halfDoorway
    }
}

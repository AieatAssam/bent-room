import BentWorld

/// One room instance to draw, with the angular wedge through which the eye can see it.
public struct VisibleRoom: Hashable, Sendable {
    public let room: RoomID
    /// Where the room is drawn, in the coordinates of the room the eye is in.
    public let placement: Placement
    /// The directions from the eye through which this instance can be seen.
    public let wedge: Wedge
    /// Doorways crossed from the eye's room to reach this instance.
    public let depth: Int
}

/// Plan-view visibility through doorways: which room instances can be seen from an eye,
/// and through which wedge of directions (brief, section 5).
public enum Visibility {
    /// How many doorways deep the view reaches before fog hides the cut-off. The brief says 4, but
    /// at 4 the nearest place where drawing stops is 2.41 rooms from the eye, and the fog needed to
    /// hide it blanks out the second room. At 5 it is 3.06 rooms (`SceneBuilderTests`).
    public static let defaultDepthLimit = 5

    /// How far inside its room the eye is kept for the wedge calculation: a nanometre, enough in
    /// Double for a doorway to have an angular width. It must stay far below a pixel. The clip planes
    /// pass through the real eye, so a wedge worked out from a point further away misses the jambs
    /// and leaves a crack beside them. At a tenth of a millimetre the crack showed.
    public static let eyeMargin = 1e-9

    /// Every room instance visible from `eye`, starting in `room`, out to `depthLimit` doorways.
    ///
    /// The first instance is the eye's own room, with the identity placement and the full circle.
    /// Each further instance is reached through a doorway, and its wedge is the part of its
    /// parent's wedge that passes through that doorway's two jambs as seen from the eye.
    public static func visibleRooms(from eye: Vec2, in room: RoomID, graph: some RoomGraph,
                                    layout: RoomLayout, depthLimit: Int) -> [VisibleRoom] {
        var rooms: [VisibleRoom] = []
        // An eye exactly on a doorway line sees nothing through that doorway, because the
        // opening has no width from there. Keep the eye a hair inside its own room.
        let reach = layout.halfRoom - eyeMargin
        let eye = Vec2(min(max(eye.x, -reach), reach), min(max(eye.y, -reach), reach))
        draw(room, placement: .identity, wedge: .full, depth: 0, enteredThrough: nil,
             eye: eye, graph: graph, layout: layout, depthLimit: depthLimit, into: &rooms)
        return rooms
    }

    /// Records one instance, then recurses through every doorway except the one the
    /// recursion arrived by. `entrance` is that doorway, in this room's own coordinates.
    private static func draw(_ room: RoomID, placement: Placement, wedge: Wedge, depth: Int,
                             enteredThrough entrance: Edge?, eye: Vec2, graph: some RoomGraph,
                             layout: RoomLayout, depthLimit: Int, into rooms: inout [VisibleRoom]) {
        rooms.append(VisibleRoom(room: room, placement: placement, wedge: wedge, depth: depth))
        guard depth < depthLimit else { return }
        for edge in Edge.allCases where edge != entrance {
            guard let join = graph.neighbour(of: room, through: edge),
                  let doorway = doorwayWedge(from: eye, placement: placement, edge: edge, layout: layout),
                  let throughDoorway = wedge.intersection(doorway) else {
                continue
            }
            draw(join.room,
                 placement: placement.stepped(through: edge, join: join, roomSize: layout.roomSize),
                 wedge: throughDoorway,
                 depth: depth + 1,
                 enteredThrough: graph.returnEdge(for: join, enteredThrough: edge),
                 eye: eye, graph: graph, layout: layout, depthLimit: depthLimit, into: &rooms)
        }
    }

    /// The wedge of directions from `eye` through the doorway in `edge` of a room drawn with
    /// `placement`. Nil if the eye is not on the room's side of that doorway.
    private static func doorwayWedge(from eye: Vec2, placement: Placement, edge: Edge,
                                     layout: RoomLayout) -> Wedge? {
        let jambs = layout.jambs(edge)
        let left = placement.apply(jambs.left)
        let right = placement.apply(jambs.right)
        // `Wedge.through` needs the segment ordered as seen from the room's inside, facing the
        // doorway. A mirrored placement reverses that order, so the two jambs swap.
        if placement.transform.mirrored {
            return Wedge.through(from: eye, left: right, right: left)
        }
        return Wedge.through(from: eye, left: left, right: right)
    }
}

/// The plan-view dimensions of one square room, in metres. Every room in a level
/// is the same size as one physical cell, so walking stays 1:1.
public struct RoomLayout: Hashable, Sendable {
    /// Doorways are this fraction of the room's width, centred on each side (brief, section 5).
    public static let doorwayFraction = 0.7
    /// Thickness of the card each wall is cut from. Half of it lies in each of the two
    /// rooms a wall separates. 8 cm reads as thick card at room scale without eating floor.
    public static let wallThickness = 0.08
    /// Side of the square pillar at every grid corner. Wider than the walls so that it
    /// reads as a pillar and hides the point where the curvature lives.
    public static let pillarSide = 0.2

    /// A nanometre. A point exactly on the line between two cells can come out a rounding
    /// error outside the room once the cell centre is subtracted; this keeps it inside.
    public static let boundarySlack = 1e-9

    /// Side length of the room, equal to the physical cell size.
    public let roomSize: Double

    public init(roomSize: Double) {
        self.roomSize = roomSize
    }

    public var halfRoom: Double { roomSize / 2 }
    public var halfDoorway: Double { roomSize * RoomLayout.doorwayFraction / 2 }
    public var halfWall: Double { RoomLayout.wallThickness / 2 }
    public var halfPillar: Double { RoomLayout.pillarSide / 2 }

    /// The midpoint of the doorway in `edge`, in room coordinates (origin at the room's centre).
    public func doorwayCentre(_ edge: Edge) -> Vec2 {
        edge.direction * halfRoom
    }

    /// The two ends of the doorway opening in `edge`, on the room's boundary line.
    /// `left` and `right` are as seen from inside the room, facing the doorway.
    public func jambs(_ edge: Edge) -> (left: Vec2, right: Vec2) {
        let leftward = edge.rotated(byQuarterTurns: 1).direction
        let centre = doorwayCentre(edge)
        return (centre + leftward * halfDoorway, centre - leftward * halfDoorway)
    }

    /// Whether `point`, in room coordinates, is inside a wall or pillar rather than on
    /// open floor or in a doorway opening. Points outside the room's square count as solid.
    public func isSolid(_ point: Vec2) -> Bool {
        let ax = abs(point.x)
        let ay = abs(point.y)
        if ax > halfRoom + RoomLayout.boundarySlack || ay > halfRoom + RoomLayout.boundarySlack { return true }
        if ax > halfRoom - halfPillar && ay > halfRoom - halfPillar { return true }
        if ax > halfRoom - halfWall && ay > halfDoorway { return true }
        if ay > halfRoom - halfWall && ax > halfDoorway { return true }
        return false
    }
}

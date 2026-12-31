/// One square of the physical play area. (0, 0) is the south-west cell.
public struct GridCell: Hashable, Sendable {
    public var x: Int
    public var y: Int
    public init(x: Int, y: Int) { self.x = x; self.y = y }

    public func stepped(_ edge: Edge) -> GridCell {
        GridCell(x: x + Int(edge.direction.x), y: y + Int(edge.direction.y))
    }
}

/// The physical play area: `columns` by `rows` square cells.
public struct PlayGrid: Hashable, Sendable {
    public let columns: Int
    public let rows: Int
    public init(columns: Int, rows: Int) { self.columns = columns; self.rows = rows }

    public func contains(_ cell: GridCell) -> Bool {
        (0..<columns).contains(cell.x) && (0..<rows).contains(cell.y)
    }

    public var cells: [GridCell] {
        (0..<rows).flatMap { y in (0..<columns).map { x in GridCell(x: x, y: y) } }
    }
}

/// Where the player is: which virtual room fills which physical cell, and how
/// that room is turned and mirrored relative to the real floor.
public struct PlayerState: Hashable, Sendable {
    public var room: RoomID
    /// Maps the room's own directions to physical ones.
    public var pose: D4
    public var cell: GridCell

    public init(room: RoomID, pose: D4 = .identity, cell: GridCell) {
        self.room = room
        self.pose = pose
        self.cell = cell
    }

    public var orientation: Int { pose.quarterTurns }
    public var mirrored: Bool { pose.mirrored }
}

import BentWorld

/// The physical play area, in its own coordinates: the south-west corner is the
/// origin, x runs east and y runs north, in metres. The AR layer converts device
/// positions into these coordinates before anything here sees them.
public struct PlayArea: Hashable, Sendable {
    public let grid: PlayGrid
    public let layout: RoomLayout

    public init(grid: PlayGrid, cellSize: Double) {
        self.grid = grid
        self.layout = RoomLayout(roomSize: cellSize)
    }

    public var cellSize: Double { layout.roomSize }
    public var width: Double { Double(grid.columns) * cellSize }
    public var depth: Double { Double(grid.rows) * cellSize }

    /// The cell containing `point`, or nil outside the play area.
    public func cell(containing point: Vec2) -> GridCell? {
        guard point.x >= 0, point.y >= 0, point.x < width, point.y < depth else { return nil }
        return GridCell(x: Int(point.x / cellSize), y: Int(point.y / cellSize))
    }

    public func centre(of cell: GridCell) -> Vec2 {
        Vec2((Double(cell.x) + 0.5) * cellSize, (Double(cell.y) + 0.5) * cellSize)
    }

    /// Distance from `point` to the nearest edge of the play area: positive inside,
    /// negative outside.
    public func distanceInsideBoundary(_ point: Vec2) -> Double {
        min(point.x, point.y, width - point.x, depth - point.y)
    }
}

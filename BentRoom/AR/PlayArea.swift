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

    /// The cell containing `point`, or nil outside the play area. A point just inside the far edge can
    /// divide to exactly the grid's size, so the index is clamped to the last cell.
    public func cell(containing point: Vec2) -> GridCell? {
        guard point.x >= 0, point.y >= 0, point.x < width, point.y < depth else { return nil }
        let column = min(Int(point.x / cellSize), grid.columns - 1)
        let row = min(Int(point.y / cellSize), grid.rows - 1)
        return GridCell(x: column, y: row)
    }

    public func centre(of cell: GridCell) -> Vec2 {
        Vec2((Double(cell.x) + 0.5) * cellSize, (Double(cell.y) + 0.5) * cellSize)
    }

    /// Distance from `point` to the nearest edge of the play area: positive inside,
    /// negative outside.
    public func distanceInsideBoundary(_ point: Vec2) -> Double {
        nearestEdge(to: point).distance
    }

    /// The nearest edge of the play area to `point`: its distance (positive inside, negative outside)
    /// and the unit direction that points out through that edge.
    public func nearestEdge(to point: Vec2) -> (distance: Double, outward: Vec2) {
        var nearest = (distance: point.x, outward: Vec2(-1, 0))
        let others = [(width - point.x, Vec2(1, 0)), (point.y, Vec2(0, -1)), (depth - point.y, Vec2(0, 1))]
        for (distance, outward) in others where distance < nearest.distance {
            nearest = (distance, outward)
        }
        return nearest
    }
}

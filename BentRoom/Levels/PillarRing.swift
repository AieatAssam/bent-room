import BentWorld

/// The geometry of one pillar in level 3 (brief, section 6).
///
/// A pillar is the corner shared by four cells. Its quadrant, seen from a cell, is the corner of that
/// cell it sits on: 0 for north-east, then 1 north-west, 2 south-west and 3 south-east, counting
/// anticlockwise. Walking anticlockwise round the pillar from a cell, the doors are that quadrant's
/// edge and then the next three in turn. The fifth door is the first again, so five rooms are walked
/// through, and the circuit ends in the room it began in.
enum PillarRing {
    /// The doors of one anticlockwise circuit round the pillar, from the cell in `quadrant`.
    static func doors(quadrant: Int) -> [Edge] {
        (0..<5).map { Edge(rawValue: (quadrant + $0) % 4)! }
    }

    /// The door the circuit takes next from `cell`, the cell the player is in. Of the two doors that touch
    /// `pillar`, it is the one the player did not arrive by. Before any door, `arrival` is nil and the
    /// circuit goes anticlockwise.
    static func nextDoor(round pillar: Vec2, in cell: GridCell, cellSize: Double, arrival: Edge?) -> Edge {
        let anticlockwise = Edge(rawValue: quadrant(of: pillar, in: cell, cellSize: cellSize))!
        if arrival == anticlockwise {
            return anticlockwise.rotated(byQuarterTurns: 1)
        }
        return anticlockwise
    }

    /// The quadrant of `pillar`, seen from the cell `cell`. The pillar must be a corner of that cell.
    static func quadrant(of pillar: Vec2, in cell: GridCell, cellSize: Double) -> Int {
        let centre = Vec2((Double(cell.x) + 0.5) * cellSize, (Double(cell.y) + 0.5) * cellSize)
        let east = pillar.x > centre.x
        let north = pillar.y > centre.y
        switch (north, east) {
        case (true, true): return 0
        case (true, false): return 1
        case (false, false): return 2
        case (false, true): return 3
        }
    }

    /// The interior pillar nearest `point`, in play-area coordinates. Every grid corner but those on the
    /// outer edge is interior. Equal distances go to the first corner in rows from the bottom, then columns
    /// from the left, so the choice is the same every time.
    static func nearestInteriorPillar(to point: Vec2, grid: PlayGrid, cellSize: Double) -> Vec2 {
        var nearest = Vec2(cellSize, cellSize)
        var nearestDistance = Double.infinity
        for row in 1..<grid.rows {
            for column in 1..<grid.columns {
                let corner = Vec2(Double(column) * cellSize, Double(row) * cellSize)
                let distance = (corner - point).length
                if distance < nearestDistance {
                    nearest = corner
                    nearestDistance = distance
                }
            }
        }
        return nearest
    }
}

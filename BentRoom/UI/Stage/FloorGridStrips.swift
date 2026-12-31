import BentAR
import BentWorld

/// Triangles that draw the play area's outline and cell lines on the real floor, until the level starts.
/// Plan point (x, y) is the 3D point (x, 0, −y), as everywhere else (see ARCHITECTURE.md).
///
/// Each line is a flat strip. The dark strips are wider than the light ones, so a line shows on
/// a light floor and on a dark one. All dark strips are drawn before any light one, so a dark
/// edge never covers a light line where they cross.
public struct FloorGridStrips: Equatable, Sendable {
    /// Width of a cell line's light strip, 3 cm: a strong line seen from head height.
    public static let cellLineWidth: Float = 0.03
    /// Width of the outline's light strip, 6 cm: twice a cell line, so the play area's edge reads first.
    public static let outlineWidth: Float = 0.06
    /// How much wider each dark strip is than its light one, 1.5 cm in total: 7.5 mm on each side.
    public static let edgeWidth: Float = 0.015

    /// Three vertices per triangle, on the floor.
    public let light: [SIMD3<Float>]
    /// Three vertices per triangle, on the floor.
    public let dark: [SIMD3<Float>]

    public init(area: PlayArea) {
        let width = area.width
        let depth = area.depth
        let cell = area.cellSize
        let outline: [Segment] = [
            Segment(from: Vec2(0, 0), to: Vec2(width, 0)),
            Segment(from: Vec2(width, 0), to: Vec2(width, depth)),
            Segment(from: Vec2(width, depth), to: Vec2(0, depth)),
            Segment(from: Vec2(0, depth), to: Vec2(0, 0)),
        ]
        var cellLines: [Segment] = []
        for column in 1..<area.grid.columns {
            let x = Double(column) * cell
            cellLines.append(Segment(from: Vec2(x, 0), to: Vec2(x, depth)))
        }
        for row in 1..<area.grid.rows {
            let y = Double(row) * cell
            cellLines.append(Segment(from: Vec2(0, y), to: Vec2(width, y)))
        }
        let lines = outline.map { ($0, FloorGridStrips.outlineWidth) }
            + cellLines.map { ($0, FloorGridStrips.cellLineWidth) }
        dark = lines.flatMap { line, lightWidth in
            FloorGridStrips.triangles(for: line, width: lightWidth + FloorGridStrips.edgeWidth)
        }
        light = lines.flatMap { line, lightWidth in
            FloorGridStrips.triangles(for: line, width: lightWidth)
        }
    }

    /// A straight line on the floor, in plan coordinates, in metres.
    private struct Segment {
        let from: Vec2
        let to: Vec2
    }

    /// Two triangles for one segment. The strip is extended by half its width at each end, so
    /// that the outline's corners are filled.
    private static func triangles(for segment: Segment, width: Float) -> [SIMD3<Float>] {
        let dx = segment.to.x - segment.from.x
        let dy = segment.to.y - segment.from.y
        let length = (dx * dx + dy * dy).squareRoot()
        let along = (x: dx / length, y: dy / length)
        let across = (x: -along.y, y: along.x)
        let halfWidth = Double(width) / 2
        let start = Vec2(segment.from.x - along.x * halfWidth, segment.from.y - along.y * halfWidth)
        let end = Vec2(segment.to.x + along.x * halfWidth, segment.to.y + along.y * halfWidth)
        let corners = [
            floorPoint(Vec2(start.x - across.x * halfWidth, start.y - across.y * halfWidth)),
            floorPoint(Vec2(end.x - across.x * halfWidth, end.y - across.y * halfWidth)),
            floorPoint(Vec2(end.x + across.x * halfWidth, end.y + across.y * halfWidth)),
            floorPoint(Vec2(start.x + across.x * halfWidth, start.y + across.y * halfWidth)),
        ]
        return [corners[0], corners[1], corners[2], corners[0], corners[2], corners[3]]
    }

    /// The 3D point on the floor for a plan point.
    private static func floorPoint(_ point: Vec2) -> SIMD3<Float> {
        SIMD3(Float(point.x), 0, -Float(point.y))
    }
}

import BentAR
import BentWorld

/// Triangles that draw the play area on the real ground, until the level starts: its surface, its outline and
/// its cell lines. Plan point (x, y) is the 3D point (x, 0, −y), as everywhere else (see ARCHITECTURE.md).
///
/// Each line is a flat strip. The dark strips are wider than the light ones, so a line shows on
/// light ground and on dark. All dark strips are drawn before any light one, so a dark
/// edge never covers a light line where they cross. The surface is drawn before both.
public struct FloorGridStrips: Equatable, Sendable {
    /// Width of a cell line's light strip, 3 cm: a strong line seen from head height.
    public static let cellLineWidth: Float = 0.03
    /// Width of the outline's light strip, 6 cm: twice a cell line, so the play area's edge reads first.
    public static let outlineWidth: Float = 0.06
    /// How much wider each dark strip is than its light one, 1.5 cm in total: 7.5 mm on each side.
    static let edgeWidth: Float = 0.015

    /// Two triangles that cover the whole play area, on the floor.
    public let surface: [SIMD3<Float>]
    /// Three vertices per triangle, on the floor.
    public let light: [SIMD3<Float>]
    /// Three vertices per triangle, on the floor.
    public let dark: [SIMD3<Float>]

    public init(area: PlayArea) {
        let width = area.width
        let depth = area.depth
        let corners = [Vec2(0, 0), Vec2(width, 0), Vec2(width, depth), Vec2(0, depth)]
        surface = FloorGridStrips.quad(corners)
        var lines: [(from: Vec2, to: Vec2, width: Float)] = corners.indices.map { index in
            (corners[index], corners[(index + 1) % corners.count], FloorGridStrips.outlineWidth)
        }
        for column in 1..<area.grid.columns {
            let x = Double(column) * area.cellSize
            lines.append((Vec2(x, 0), Vec2(x, depth), FloorGridStrips.cellLineWidth))
        }
        for row in 1..<area.grid.rows {
            let y = Double(row) * area.cellSize
            lines.append((Vec2(0, y), Vec2(width, y), FloorGridStrips.cellLineWidth))
        }
        dark = lines.flatMap { FloorGridStrips.strip(from: $0.from, to: $0.to, width: $0.width + FloorGridStrips.edgeWidth) }
        light = lines.flatMap { FloorGridStrips.strip(from: $0.from, to: $0.to, width: $0.width) }
    }

    /// Two triangles for one line. The strip is extended by half its width at each end, so
    /// that the outline's corners are filled.
    private static func strip(from start: Vec2, to end: Vec2, width: Float) -> [SIMD3<Float>] {
        let along = (end - start) * (Double(width) / 2 / (end - start).length)
        let across = Vec2(-along.y, along.x)
        return quad([start - along - across, end + along - across, end + along + across, start - along + across])
    }

    /// Two triangles on the floor for four plan corners, in order round the shape.
    private static func quad(_ corners: [Vec2]) -> [SIMD3<Float>] {
        [0, 1, 2, 0, 2, 3].map { SIMD3(Float(corners[$0].x), 0, -Float(corners[$0].y)) }
    }
}

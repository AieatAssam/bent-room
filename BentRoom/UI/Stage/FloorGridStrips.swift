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

    /// Three vertices per triangle, on the floor.
    public let light: [SIMD3<Float>]
    /// Three vertices per triangle, on the floor.
    public let dark: [SIMD3<Float>]

    public init(area: PlayArea) {
        let width = area.width
        let depth = area.depth
        let cell = area.cellSize
        let outline: [FloorLineStrips.Segment] = [
            FloorLineStrips.Segment(from: Vec2(0, 0), to: Vec2(width, 0)),
            FloorLineStrips.Segment(from: Vec2(width, 0), to: Vec2(width, depth)),
            FloorLineStrips.Segment(from: Vec2(width, depth), to: Vec2(0, depth)),
            FloorLineStrips.Segment(from: Vec2(0, depth), to: Vec2(0, 0)),
        ]
        var cellLines: [FloorLineStrips.Segment] = []
        for column in 1..<area.grid.columns {
            let x = Double(column) * cell
            cellLines.append(FloorLineStrips.Segment(from: Vec2(x, 0), to: Vec2(x, depth)))
        }
        for row in 1..<area.grid.rows {
            let y = Double(row) * cell
            cellLines.append(FloorLineStrips.Segment(from: Vec2(0, y), to: Vec2(width, y)))
        }
        let strips = FloorLineStrips.edged(outline.map { ($0, FloorGridStrips.outlineWidth) }
            + cellLines.map { ($0, FloorGridStrips.cellLineWidth) })
        dark = strips.dark
        light = strips.light
    }
}

/// Triangles that draw a walked path on the real floor, with the outline's widths so that it reads like the
/// play area's edge. Neighbouring pieces meet without overlapping, so a dark edge that is drawn at partial
/// opacity does not darken twice where two points are close.
public struct FloorPathStrips: Equatable, Sendable {
    /// Three vertices per triangle, on the floor.
    public let light: [SIMD3<Float>]
    /// Three vertices per triangle, on the floor.
    public let dark: [SIMD3<Float>]

    public init(points: [Vec2]) {
        dark = FloorLineStrips.ribbon(points, width: FloorGridStrips.outlineWidth + FloorLineStrips.edgeWidth)
        light = FloorLineStrips.ribbon(points, width: FloorGridStrips.outlineWidth)
    }
}

/// The shared strip geometry of the floor lines. Each segment is a flat strip with two triangles, and
/// its dark edge is `edgeWidth` wider than its light line.
enum FloorLineStrips {
    /// How much wider each dark strip is than its light one, 1.5 cm in total: 7.5 mm on each side.
    static let edgeWidth: Float = 0.015

    /// A straight line on the floor, in plan coordinates, in metres.
    struct Segment {
        let from: Vec2
        let to: Vec2
    }

    /// The dark and light triangles for lines of the given light widths. The caller draws `dark` before `light`.
    static func edged(_ lines: [(Segment, Float)]) -> (dark: [SIMD3<Float>], light: [SIMD3<Float>]) {
        let dark = lines.flatMap { line, lightWidth in triangles(for: line, width: lightWidth + edgeWidth) }
        let light = lines.flatMap { line, lightWidth in triangles(for: line, width: lightWidth) }
        return (dark, light)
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

    /// The cosine of the sharpest bend that is mitred: 104 degrees, so that a room's square corner, walked a
    /// little too far round, still is. Our choice.
    private static let mitreLimit = -0.25

    /// Triangles for a walked polyline of the given width, with no overlap between its pieces. Each segment is
    /// a rectangle cut where it meets the next, along the line that bisects the two directions, so the pieces on
    /// either side of a joint share that line. The outside of each bend is filled by a mitred join. A bend sharper
    /// than `mitreLimit`, such as a step back or a tremble while standing, is joined bluntly and may overlap,
    /// since a mitre there would be a long spike. Consecutive equal points add no segment.
    static func ribbon(_ points: [Vec2], width: Float) -> [SIMD3<Float>] {
        var vertices: [Vec2] = []
        for point in points where vertices.last != point {
            vertices.append(point)
        }
        guard vertices.count >= 2 else { return [] }
        let halfWidth = Double(width) / 2
        let directions = zip(vertices, vertices.dropFirst()).map { from, to in (to - from) * (1 / (to - from).length) }
        let normals = directions.map { Vec2(-$0.y, $0.x) }
        /// Whether the segments on either side of the joint at `vertices[index]` are cut and mitred.
        func isMitred(_ index: Int) -> Bool { directions[index - 1].dot(directions[index]) >= mitreLimit }
        var polygons: [[Vec2]] = []
        for index in directions.indices {
            let a = vertices[index]
            let b = vertices[index + 1]
            let d = directions[index]
            let n = normals[index] * halfWidth
            var polygon = [a + n, b + n, b - n, a - n]
            if index > 0, isMitred(index) {
                let bisector = directions[index - 1] + d
                polygon = clip(polygon) { ($0 - a).dot(bisector) }
            }
            if index + 1 < directions.count, isMitred(index + 1) {
                let bisector = d + directions[index + 1]
                polygon = clip(polygon) { -($0 - b).dot(bisector) }
            }
            polygons.append(polygon)
        }
        for index in directions.indices.dropFirst() {
            let d1 = directions[index - 1]
            let d2 = directions[index]
            // The outside of a left turn is on the right, and the other way round.
            let side = d1.cross(d2) > 0 ? -halfWidth : halfWidth
            let v = vertices[index]
            let outer1 = normals[index - 1] * side
            let outer2 = normals[index] * side
            if isMitred(index) {
                let tip = v + (outer1 + outer2) * (1 / (1 + d1.dot(d2)))
                polygons.append([v, v + outer1, tip, v + outer2])
            } else {
                polygons.append([v, v + outer1, v + outer2])
            }
        }
        return polygons.flatMap(triangles(of:))
    }

    /// The part of a convex polygon where `value` is not negative.
    private static func clip(_ polygon: [Vec2], by value: (Vec2) -> Double) -> [Vec2] {
        var kept: [Vec2] = []
        for (index, current) in polygon.enumerated() {
            let next = polygon[(index + 1) % polygon.count]
            let now = value(current)
            let later = value(next)
            if now >= 0 {
                kept.append(current)
            }
            if (now >= 0) != (later >= 0) {
                kept.append(current + (next - current) * (now / (now - later)))
            }
        }
        return kept
    }

    /// Fans a convex polygon into triangles on the floor. A triangle with no area, as a straight joint gives, is left out.
    private static func triangles(of polygon: [Vec2]) -> [SIMD3<Float>] {
        guard polygon.count >= 3 else { return [] }
        return (1..<(polygon.count - 1)).flatMap { index -> [SIMD3<Float>] in
            let a = polygon[0]
            let b = polygon[index]
            let c = polygon[index + 1]
            guard (b - a).cross(c - a) != 0 else { return [] }
            return [floorPoint(a), floorPoint(b), floorPoint(c)]
        }
    }

    /// The 3D point on the floor for a plan point.
    private static func floorPoint(_ point: Vec2) -> SIMD3<Float> {
        SIMD3(Float(point.x), 0, -Float(point.y))
    }
}

/// Twelve chiral shapes for signs, each drawn on a 5-wide by 7-tall grid. A glyph's mirror image
/// is a different shape, so a mirrored room's sign can be told apart.
public enum Glyph: Int, CaseIterable, Sendable {
    case f, g, j, l, p, r, s, z, n, q, two, seven

    /// The bitmap, top row first. "#" is card and "." is empty.
    public var rows: [String] {
        switch self {
        case .f: return ["#####", "#....", "#....", "####.", "#....", "#....", "#...."]
        case .g: return [".####", "#....", "#....", "#.###", "#...#", "#...#", ".###."]
        case .j: return ["..###", "...#.", "...#.", "...#.", "#..#.", "#..#.", ".##.."]
        case .l: return ["#....", "#....", "#....", "#....", "#....", "#....", "#####"]
        case .p: return ["####.", "#...#", "#...#", "####.", "#....", "#....", "#...."]
        case .r: return ["####.", "#...#", "#...#", "####.", "#.#..", "#..#.", "#...#"]
        case .s: return [".####", "#....", "#....", ".###.", "....#", "....#", "####."]
        case .z: return ["#####", "....#", "...#.", "..#..", ".#...", "#....", "#####"]
        case .n: return ["#...#", "##..#", "#.#.#", "#..##", "#...#", "#...#", "#...#"]
        case .q: return [".###.", "#...#", "#...#", "#...#", "#.#.#", "#..#.", ".##.#"]
        case .two: return [".###.", "#...#", "....#", "...#.", "..#..", ".#...", "#####"]
        case .seven: return ["#####", "....#", "...#.", "..#..", ".#...", ".#...", ".#..."]
        }
    }

    /// The width that keeps the glyph's 5 × 7 proportions at `height`.
    public func width(forHeight height: Float) -> Float {
        height * Float(rows[0].count) / Float(rows.count)
    }

    /// Boxes that draw the glyph. Each horizontal run of card cells becomes one thin box.
    ///
    /// The glyph is centred on `centre`. Its horizontal axis is turned `yaw` about the vertical
    /// axis, and it is `width` by `height` and `depth` thick. When `lyingFlat` is false the glyph
    /// stands upright, with its thickness along the normal (right × up). When it is true the
    /// glyph lies on the floor, its top towards plan north (−z) at zero yaw, and its thickness
    /// is vertical.
    public func pieces(centre: SIMD3<Float>, yaw: Float, width: Float, height: Float, depth: Float,
                       lyingFlat: Bool, material: Material) -> [CardPiece] {
        let rows = self.rows
        let cellWidth = width / Float(rows[0].count)
        let cellHeight = height / Float(rows.count)
        let axes = CardMath.yawAxes(yaw)
        let right = axes.x
        let up = lyingFlat ? -axes.z : SIMD3<Float>(0, 1, 0)

        var pieces: [CardPiece] = []
        for (row, text) in rows.enumerated() {
            let cells = Array(text)
            var column = 0
            while column < cells.count {
                guard cells[column] == "#" else {
                    column += 1
                    continue
                }
                let start = column
                while column < cells.count && cells[column] == "#" { column += 1 }
                let across = (Float(start) + Float(column)) / 2 * cellWidth - width / 2
                let down = height / 2 - (Float(row) + 0.5) * cellHeight
                let halfRun = Float(column - start) * cellWidth / 2
                let halfSize = lyingFlat
                    ? SIMD3(halfRun, depth / 2, cellHeight / 2)
                    : SIMD3(halfRun, cellHeight / 2, depth / 2)
                pieces.append(CardPiece(centre: centre + right * across + up * down,
                                        halfSize: halfSize, yaw: yaw, material: material))
            }
        }
        return pieces
    }
}

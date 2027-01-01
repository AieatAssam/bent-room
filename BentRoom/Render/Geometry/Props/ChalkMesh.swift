import BentWorld

/// Chalk tally marks on the floor: up to five strokes. Four strokes stand north–south, 4 cm
/// apart and centred on the origin. A fifth stroke crosses the other four on a diagonal.
public enum ChalkMesh {
    /// Length of each stroke, 16 cm: long enough to cross the others on the diagonal.
    static let strokeLength: Float = 0.16
    /// Width of a stroke, 1.5 cm: a chalk line.
    static let strokeWidth: Float = 0.015
    /// Thickness of a stroke: its top is `FloorLayers.chalkTop`, 4 mm, above the floor sign.
    static let strokeThickness: Float = FloorLayers.chalkTop
    /// Distance between neighbouring strokes, 4 cm: clear gaps so each one reads as a tally.
    static let spacing: Float = 0.04
    /// Number of upright strokes, 4: the fifth stroke crosses these.
    static let uprightCount = 4
    /// Turn of the diagonal stroke, 45 degrees: it crosses the four uprights at an angle.
    static let diagonalYaw: Float = Float.pi / 4

    /// The strokes for a tally of `count` (1 to 5). The fifth is the yawed diagonal stroke.
    public static func pieces(count: Int) -> [CardPiece] {
        precondition((1...PropKeys.maximumChalkCount).contains(count), "chalk marks count from 1 to 5")
        let uprights = min(count, uprightCount)
        var pieces: [CardPiece] = []
        for i in 0..<uprights {
            let x = (Float(i) - Float(uprights - 1) / 2) * spacing
            pieces.append(CardPiece(centre: SIMD3(x, strokeThickness / 2, 0),
                                    halfSize: SIMD3(strokeWidth / 2, strokeThickness / 2, strokeLength / 2),
                                    material: .chalk))
        }
        if count == PropKeys.maximumChalkCount {
            pieces.append(CardPiece(centre: SIMD3(0, strokeThickness / 2, 0),
                                    halfSize: SIMD3(strokeWidth / 2, strokeThickness / 2, strokeLength / 2),
                                    yaw: diagonalYaw, material: .chalk))
        }
        return pieces
    }

    /// The tally's mesh for `count` strokes, with light from the normal alone.
    public static func mesh(count: Int) -> Mesh {
        MeshBuilder.mesh(pieces: pieces(count: count), baker: nil)
    }
}

import BentWorld

/// The chalk ring round a pillar's foot: a square ring of four flat card strips on the floor,
/// centred on the origin. The pillar stands in its inner square, so the ring reads as round its foot.
public enum PillarRingMesh {
    /// Half the outer side of the ring, 16 cm: a 32 cm square, so the pillar's 20 cm side sits inside it.
    static let outerHalf: Float = 0.16
    /// Width of the chalk line, 1.5 cm: the same chalk as the tally marks.
    static let lineWidth: Float = 0.015
    /// Thickness of the chalk, 3 mm: flat on the floor.
    static let thickness: Float = 0.003

    /// The ring's four strips (floor material), one on each side of the square.
    public static func pieces() -> [CardPiece] {
        let half = lineWidth / 2
        let along = outerHalf
        let across = outerHalf - half
        let y = thickness / 2
        let halfY = thickness / 2
        return [
            CardPiece(centre: SIMD3(0, y, -across), halfSize: SIMD3(along, halfY, half), material: .sign),
            CardPiece(centre: SIMD3(0, y, across), halfSize: SIMD3(along, halfY, half), material: .sign),
            CardPiece(centre: SIMD3(across, y, 0), halfSize: SIMD3(half, halfY, along), material: .sign),
            CardPiece(centre: SIMD3(-across, y, 0), halfSize: SIMD3(half, halfY, along), material: .sign),
        ]
    }

    /// The ring's mesh, with light from the normal alone.
    public static func mesh() -> Mesh {
        MeshBuilder.mesh(pieces: pieces(), baker: nil)
    }
}

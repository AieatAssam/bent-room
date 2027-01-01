import BentWorld

/// The chalk ring round a pillar's foot: a square ring of four flat card strips on the floor,
/// centred on the origin. The pillar stands in its inner square, so the ring reads as round its foot.
public enum PillarRingMesh {
    /// Half the outer side of the ring, 22 cm: clear floor shows between it and the pillar's 20 cm side, so
    /// the ring is seen from eye height and not hidden by the pillar. Our choice.
    static let outerHalf: Float = 0.22
    /// Width of the chalk line, 4 cm: wide enough to find from across the play area, since the level's first
    /// instruction depends on it. Our choice.
    static let lineWidth: Float = 0.04
    /// Thickness of the chalk: its top is `FloorLayers.chalkTop`, over the floor sign, like the tally marks.
    static let thickness: Float = FloorLayers.chalkTop

    /// The ring's four chalk strips, one on each side of the square.
    public static func pieces() -> [CardPiece] {
        let half = lineWidth / 2
        let along = outerHalf
        let across = outerHalf - half
        let y = thickness / 2
        let halfY = thickness / 2
        return [
            CardPiece(centre: SIMD3(0, y, -across), halfSize: SIMD3(along, halfY, half), material: .chalk),
            CardPiece(centre: SIMD3(0, y, across), halfSize: SIMD3(along, halfY, half), material: .chalk),
            CardPiece(centre: SIMD3(across, y, 0), halfSize: SIMD3(half, halfY, along), material: .chalk),
            CardPiece(centre: SIMD3(-across, y, 0), halfSize: SIMD3(half, halfY, along), material: .chalk),
        ]
    }

    /// The ring's mesh, with light from the normal alone.
    public static func mesh() -> Mesh {
        MeshBuilder.mesh(pieces: pieces(), baker: nil)
    }
}

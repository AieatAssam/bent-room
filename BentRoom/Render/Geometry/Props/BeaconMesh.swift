import BentWorld

/// The beacon: a thin post about 1.6 m tall with three square plates stacked near the top,
/// each turned to a different yaw so that the stack does not look like a column.
public enum BeaconMesh {
    /// Half the width of the post, 1.5 cm: a 3 cm card post, thin enough to be found by walking.
    static let postHalf: Float = 0.015
    /// Height of the post, 1.6 m: about head height over the top of the phone's view.
    static let postHeight: Float = 1.6
    /// Half the side of a plate, 8 cm: a 16 cm square, wide enough to catch the eye from across a room.
    static let plateHalf: Float = 0.08
    /// Thickness of a plate, 1.6 cm: a card plate.
    static let plateThickness: Float = 0.016
    /// Heights of the three plates' centres, 1.36, 1.44 and 1.52 m: a stack in the top 25 cm.
    static let plateHeights: [Float] = [1.36, 1.44, 1.52]
    /// Yaws of the three plates, 0, 0.5 and 1.0 radians: each plate is turned by a different amount.
    static let plateYaws: [Float] = [0, 0.5, 1.0]

    /// The beacon's boxes, all card (prop material).
    public static func pieces() -> [CardPiece] {
        var pieces = [
            CardPiece(centre: SIMD3(0, postHeight / 2, 0),
                      halfSize: SIMD3(postHalf, postHeight / 2, postHalf), material: .prop),
        ]
        for (height, yaw) in zip(plateHeights, plateYaws) {
            pieces.append(CardPiece(centre: SIMD3(0, height, 0),
                                    halfSize: SIMD3(plateHalf, plateThickness / 2, plateHalf),
                                    yaw: yaw, material: .prop))
        }
        return pieces
    }

    /// The beacon's mesh, with light from the normal alone.
    public static func mesh() -> Mesh {
        MeshBuilder.mesh(pieces: pieces(), baker: nil)
    }
}

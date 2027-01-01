import BentWorld

/// The lock: a waist-high post with a flat plate on top. The plate carries a raised keyhole
/// that is the key's outline flipped north–south, so the key only fits when one is mirrored.
public enum LockMesh {
    /// Height of the plate's top, 0.90 m: waist high, like the railings.
    static let plateTop: Float = 0.90
    /// Thickness of the plate, 2 cm: the same card as the key.
    static let plateThickness: Float = 0.02
    /// Half the width of the post, 5 cm: a sturdy card post.
    static let postHalf: Float = 0.05
    /// Half the plate's north–south width, 10 cm: a 20 cm plate, wide enough for the teeth on the south side.
    static let plateHalfWidth: Float = 0.10
    /// Half the plate's east–west length, 13 cm: a little longer than the keyhole (0.24 m),
    /// so the whole keyhole sits on the plate.
    static let plateHalfLength: Float = 0.13

    /// The stand's boxes (door material) and the keyhole (sign material). The keyhole sits on the plate.
    public static func pieces() -> [CardPiece] {
        let plateBottom = plateTop - plateThickness
        let post = CardPiece(centre: SIMD3(0, plateBottom / 2, 0),
                             halfSize: SIMD3(postHalf, plateBottom / 2, postHalf), material: .door)
        let plate = CardPiece(centre: SIMD3(0, plateBottom + plateThickness / 2, 0),
                              halfSize: SIMD3(plateHalfLength, plateThickness / 2, plateHalfWidth),
                              material: .door)
        let keyhole = KeyMesh.outline(mirrored: true, bottom: plateTop, material: .sign)
        return [post, plate] + keyhole
    }

    /// The lock's mesh, with light from the normal alone.
    public static func mesh() -> Mesh {
        MeshBuilder.mesh(pieces: pieces(), baker: nil)
    }
}

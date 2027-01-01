import BentWorld

/// The stand under the key on the flip level: a thin post with a flat top, from the floor up to the
/// key's height. The key lies flat on the top, so it is not floating.
public enum KeyStandMesh {
    /// Height of the flat top, 1.0 m: the height the key rests at, about waist height.
    public static let height: Float = 1.0
    /// Half the side of the post, 2 cm: a 4 cm card post.
    static let postHalf: Float = 0.02
    /// Half the side of the flat top, 7 cm: a little wider than the key's bow, so the key rests on it.
    static let topHalf: Float = 0.07
    /// Thickness of the flat top, 2 cm: the same card as the key.
    static let topThickness: Float = 0.02

    /// The post and its flat top (door material).
    public static func pieces() -> [CardPiece] {
        let postHeight = height - topThickness
        return [
            CardPiece(centre: SIMD3(0, postHeight / 2, 0),
                      halfSize: SIMD3(postHalf, postHeight / 2, postHalf), material: .door),
            CardPiece(centre: SIMD3(0, height - topThickness / 2, 0),
                      halfSize: SIMD3(topHalf, topThickness / 2, topHalf), material: .door),
        ]
    }

    /// The stand's mesh, with light from the normal alone.
    public static func mesh() -> Mesh {
        MeshBuilder.mesh(pieces: pieces(), baker: nil)
    }
}

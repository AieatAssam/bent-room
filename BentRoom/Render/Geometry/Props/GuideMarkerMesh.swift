import BentWorld

/// The guide's marker: a card arrow that points down at the thing to reach next, hung over it. It is square
/// in plan, so it reads the same from every side. The origin is at its tip.
public enum GuideMarkerMesh {
    /// The layers from the tip up: the top of each, and half its width, in metres. 11 cm tall and 8 cm wide, so
    /// it is plain from across a room and does not hide what is behind it from an arm's length.
    static let layers: [(top: Float, half: Float)] = [(0.012, 0.008), (0.024, 0.019), (0.036, 0.030), (0.048, 0.041), (0.11, 0.015)]

    public static func pieces() -> [CardPiece] {
        var bottom: Float = 0
        return layers.map { layer in
            defer { bottom = layer.top }
            return CardPiece(centre: SIMD3(0, (bottom + layer.top) / 2, 0),
                             halfSize: SIMD3(layer.half, (layer.top - bottom) / 2, layer.half), material: .prop)
        }
    }

    public static func mesh() -> Mesh {
        MeshBuilder.mesh(pieces: pieces(), baker: nil)
    }
}

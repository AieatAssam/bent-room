import BentWorld

/// The key, lying flat on the floor: a square bow, a shaft and three teeth on the north side.
/// The lock's keyhole is the same outline turned north–south, so the two cannot fit unless
/// one of them is mirrored (brief, section 6).
public enum KeyMesh {
    /// Length of the key, 0.24 m: a hand-sized key, and long enough to span the lock plate.
    static let length: Float = 0.24
    /// Thickness of the card key, 2 cm: the same card as the room's floor and ceiling.
    static let thickness: Float = 0.02
    /// Side of the square bow, 5 cm: big enough to hold a finger, small enough to read as a key.
    static let bowSide: Float = 0.05
    /// Width of the bow's bars and of the shaft, 1.2 cm: a cut card strip.
    static let barWidth: Float = 0.012
    /// Length of one tooth across the shaft, 1.2 cm: a card strip, the same width as the shaft.
    static let toothWidth: Float = 0.012
    /// How far a tooth reaches out from the shaft, 1.8 cm: deep enough to read as a tooth.
    static let toothDepth: Float = 0.018
    /// Where the tooth centres sit along the shaft, 2 cm apart, so the gaps read as cuts.
    static let toothXs: [Float] = [0.064, 0.084, 0.104]

    /// The key's boxes, centred on the origin, with the teeth on the north side (−z).
    public static func pieces() -> [CardPiece] {
        outline(mirrored: false, bottom: 0, material: .prop)
    }

    /// The key's outline as flat boxes, from `bottom` up by `thickness`. When `mirrored`, the
    /// outline is flipped north–south: the teeth go on the south side and every yaw is negated.
    /// The key and the lock both call this, so their outlines are exact mirror images.
    static func outline(mirrored: Bool, bottom: Float, material: Material) -> [CardPiece] {
        let half = length / 2
        let y = bottom + thickness / 2
        let halfY = thickness / 2
        let bowHalf = bowSide / 2
        let barHalf = barWidth / 2
        // The bow's centre sits so that its west face is at −length/2.
        let bowX = -half + bowHalf
        let bowEast = bowX + bowHalf
        let shaftWest = bowX + bowHalf
        let shaftEast = half
        let shaftHalfX = (shaftEast - shaftWest) / 2
        let shaftCentreX = (shaftEast + shaftWest) / 2

        var pieces: [CardPiece] = []
        // The bow is a ring of four bars around its centre.
        pieces.append(box(x: bowX, z: -bowHalf + barHalf, halfX: bowHalf, halfZ: barHalf, y: y, halfY: halfY, material: material))
        pieces.append(box(x: bowX, z: bowHalf - barHalf, halfX: bowHalf, halfZ: barHalf, y: y, halfY: halfY, material: material))
        pieces.append(box(x: -half + barHalf, z: 0, halfX: barHalf, halfZ: bowHalf, y: y, halfY: halfY, material: material))
        pieces.append(box(x: bowEast - barHalf, z: 0, halfX: barHalf, halfZ: bowHalf, y: y, halfY: halfY, material: material))
        // The shaft runs east from the bow.
        pieces.append(box(x: shaftCentreX, z: 0, halfX: shaftHalfX, halfZ: barHalf, y: y, halfY: halfY, material: material))
        // The teeth reach north from the shaft's north edge.
        let toothCentreZ = -barHalf - toothDepth / 2
        for x in toothXs {
            pieces.append(box(x: x, z: toothCentreZ, halfX: toothWidth / 2, halfZ: toothDepth / 2,
                              y: y, halfY: halfY, material: material))
        }

        guard mirrored else { return pieces }
        return pieces.map { piece in
            var flipped = piece
            flipped.centre.z = -piece.centre.z
            flipped.yaw = -piece.yaw
            return flipped
        }
    }

    /// A flat box with its horizontal extent in plan and its vertical centre at `y`.
    private static func box(x: Float, z: Float, halfX: Float, halfZ: Float, y: Float, halfY: Float,
                            material: Material) -> CardPiece {
        CardPiece(centre: SIMD3(x, y, z), halfSize: SIMD3(halfX, halfY, halfZ), material: material)
    }

    /// The key's mesh, with light from the normal alone.
    public static func mesh() -> Mesh {
        MeshBuilder.mesh(pieces: pieces(), baker: nil)
    }
}

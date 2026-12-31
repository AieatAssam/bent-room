import BentWorld

/// The player's own figure: a card person about 1.66 m tall, facing east. Its right arm (on the
/// south side) is raised forward with a phone in the hand. Its left arm hangs.
public enum FigureMesh {
    /// Height of the legs, 0.80 m: the legs run from the floor to the hips.
    static let legTop: Float = 0.80
    /// Half the width of a leg, 5 cm: a card leg.
    static let legHalf: Float = 0.05
    /// Distance of each leg from the centre line, 7 cm: legs side by side, under the torso.
    static let legOffset: Float = 0.07
    /// Height of the shoulders, 1.40 m: the top of the torso.
    static let shoulderHeight: Float = 1.40
    /// Half the front-to-back depth of the torso, 9 cm.
    static let torsoHalfDepth: Float = 0.09
    /// Half the width of the torso, 13 cm: broad enough for two arms at its sides.
    static let torsoHalfWidth: Float = 0.13
    /// Height of the neck, 8 cm: the gap between the shoulders and the head.
    static let neckHeight: Float = 0.08
    /// Half the width of the neck, 3 cm.
    static let neckHalf: Float = 0.03
    /// Half the size of the head, 9 cm: a cube head, as a card model would be cut.
    static let headHalf: Float = 0.09
    /// Half the width of an arm, 4 cm: thick enough to read as an arm on a 1.7 m card figure.
    static let armHalf: Float = 0.04
    /// Length of the hanging arm, 60 cm, from the shoulder to the hand.
    static let armLength: Float = 0.60
    /// Height of the raised arm, 1.30 m: where the phone is held, at a comfortable height to view.
    static let raisedHeight: Float = 1.30
    /// How far the raised arm reaches forward from the chest's centre, 36 cm.
    static let raisedReach: Float = 0.36
    /// Half the height of the phone, 8 cm: a 16 cm slab.
    static let phoneHalfHeight: Float = 0.08
    /// Half the width of the phone, 5 cm: a 10 cm slab.
    static let phoneHalfWidth: Float = 0.05
    /// Half the thickness of the phone, 5 mm: a card slab.
    static let phoneHalfThickness: Float = 0.005

    /// The figure's boxes. The phone is the only piece with the prop material.
    public static func pieces() -> [CardPiece] {
        let legHeight = legTop / 2
        let torsoHeight = shoulderHeight - legTop
        let torsoCentreY = (shoulderHeight + legTop) / 2
        let armCentreY = shoulderHeight - armLength / 2
        let armZ = torsoHalfWidth + armHalf
        let headBottom = shoulderHeight + neckHeight

        var pieces: [CardPiece] = []
        for z in [-legOffset, legOffset] {
            pieces.append(CardPiece(centre: SIMD3(0, legHeight, z),
                                    halfSize: SIMD3(legHalf, legHeight, legHalf), material: .figure))
        }
        pieces.append(CardPiece(centre: SIMD3(0, torsoCentreY, 0),
                                halfSize: SIMD3(torsoHalfDepth, torsoHeight / 2, torsoHalfWidth),
                                material: .figure))
        pieces.append(CardPiece(centre: SIMD3(0, shoulderHeight + neckHeight / 2, 0),
                                halfSize: SIMD3(neckHalf, neckHeight / 2, neckHalf), material: .figure))
        pieces.append(CardPiece(centre: SIMD3(0, headBottom + headHalf, 0),
                                halfSize: SIMD3(headHalf, headHalf, headHalf), material: .figure))
        // The left arm (north side, −z) hangs from the shoulder.
        pieces.append(CardPiece(centre: SIMD3(0, armCentreY, -armZ),
                                halfSize: SIMD3(armHalf, armLength / 2, armHalf), material: .figure))
        // The right arm (south side, +z) is raised forward, the phone in its hand.
        let armCentreX = raisedReach / 2
        pieces.append(CardPiece(centre: SIMD3(armCentreX, raisedHeight, armZ),
                                halfSize: SIMD3(raisedReach / 2, armHalf, armHalf),
                                material: .figure))
        pieces.append(CardPiece(centre: SIMD3(raisedReach + phoneHalfThickness, raisedHeight, armZ),
                                halfSize: SIMD3(phoneHalfThickness, phoneHalfHeight, phoneHalfWidth),
                                material: .prop))
        return pieces
    }

    /// The figure's mesh, with light from the normal alone.
    public static func mesh() -> Mesh {
        MeshBuilder.mesh(pieces: pieces(), baker: nil)
    }
}

import BentWorld

/// A small paper lantern standing on the floor: a square base, four corner posts, a stepped cap
/// and a handle that leans north, so the lantern is not mirror-symmetric.
public enum LanternMesh {
    /// Height of the base, 1.2 cm: a thin card plate.
    static let baseThickness: Float = 0.012
    /// Half the side of the base, 5 cm: a 10 cm square, the lantern's footprint.
    static let baseHalf: Float = 0.05
    /// Half the side of a corner post, 5 mm: a thin card post.
    static let postHalf: Float = 0.005
    /// Distance of each corner post from the lantern's centre, 4.5 cm: just inside the base.
    static let postOffset: Float = 0.045
    /// Height of the posts above the base, 24 cm: makes the lantern about 0.30 m tall with its cap.
    static let postHeight: Float = 0.24
    /// Half the side of the cap's lower step, 6 cm: a little wider than the base, as a roof overhangs.
    static let capHalf: Float = 0.06
    /// Thickness of the cap's lower step, 2 cm.
    static let capThickness: Float = 0.02
    /// Half the side of the cap's upper step, 3.5 cm.
    static let roofHalf: Float = 0.035
    /// Thickness of the cap's upper step, 1.6 cm.
    static let roofThickness: Float = 0.016
    /// Half the side of the finial on top of the cap, 1.2 cm.
    static let finialHalf: Float = 0.012
    /// Height of the finial, 1.2 cm: the top of the lantern body, 30 cm above the floor.
    static let finialHeight: Float = 0.012
    /// Half the width of a handle segment, 4 mm: matches the posts.
    static let handleHalf: Float = 0.004
    /// Height of one handle segment, 1 cm: short segments that step up in a lean.
    static let handleStep: Float = 0.01
    /// How far each handle segment moves north of the one below, 6 mm: the lean that breaks symmetry.
    static let handleLean: Float = 0.006
    /// Number of handle segments, 4: the handle rises 4 cm above the finial.
    static let handleSegments = 4

    /// The lantern's boxes, all card (prop material).
    public static func pieces() -> [CardPiece] {
        let base = CardPiece(centre: SIMD3(0, baseThickness / 2, 0),
                             halfSize: SIMD3(baseHalf, baseThickness / 2, baseHalf), material: .prop)
        var pieces = [base]

        let postBottom = baseThickness
        let postCentreY = postBottom + postHeight / 2
        for x in [-postOffset, postOffset] {
            for z in [-postOffset, postOffset] {
                pieces.append(CardPiece(centre: SIMD3(x, postCentreY, z),
                                        halfSize: SIMD3(postHalf, postHeight / 2, postHalf), material: .prop))
            }
        }

        // The cap is two steps, then a finial.
        let capBottom = postBottom + postHeight
        pieces.append(CardPiece(centre: SIMD3(0, capBottom + capThickness / 2, 0),
                                halfSize: SIMD3(capHalf, capThickness / 2, capHalf), material: .prop))
        let roofBottom = capBottom + capThickness
        pieces.append(CardPiece(centre: SIMD3(0, roofBottom + roofThickness / 2, 0),
                                halfSize: SIMD3(roofHalf, roofThickness / 2, roofHalf), material: .prop))
        let finialBottom = roofBottom + roofThickness
        pieces.append(CardPiece(centre: SIMD3(0, finialBottom + finialHeight / 2, 0),
                                halfSize: SIMD3(finialHalf, finialHeight / 2, finialHalf), material: .prop))

        // The handle rises from the finial in short segments, each a little further north.
        for i in 0..<handleSegments {
            let y = finialBottom + finialHeight + handleStep * (Float(i) + 0.5)
            let z = -handleLean * Float(i)
            pieces.append(CardPiece(centre: SIMD3(0, y, z),
                                    halfSize: SIMD3(handleHalf, handleStep / 2, handleHalf), material: .prop))
        }
        return pieces
    }

    /// The lantern's mesh, with light from the normal alone.
    public static func mesh() -> Mesh {
        MeshBuilder.mesh(pieces: pieces(), baker: nil)
    }
}

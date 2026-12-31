import BentWorld

/// The compass needle: a flat arrow 18 cm long, lying on the floor and pointing east. It is a
/// shaft and a two-step head, so the point reads as stepped card.
public enum CompassMesh {
    /// Thickness of the needle, 1 cm: a card needle, thick enough to see from standing height.
    static let thickness: Float = 0.01
    /// Half the needle's length, 9 cm: the needle is 18 cm from tail to tip.
    static let halfLength: Float = 0.09
    /// Width of the shaft, 1.2 cm: a thin card strip.
    static let shaftWidth: Float = 0.012
    /// Length of the wide head step, 4 cm.
    static let firstStepLength: Float = 0.04
    /// Width of the wide head step, 4 cm: the base of the arrowhead.
    static let firstStepWidth: Float = 0.04
    /// Length of the narrow tip step, 2 cm.
    static let secondStepLength: Float = 0.02
    /// Width of the narrow tip step, 2 cm.
    static let secondStepWidth: Float = 0.02

    /// The needle's boxes, centred on the origin and pointing east (+x), all card (prop material).
    public static func pieces() -> [CardPiece] {
        let tip = halfLength
        let firstStepEnd = tip - secondStepLength
        let shaftEnd = firstStepEnd - firstStepLength
        var pieces: [CardPiece] = []
        // The shaft runs from the tail (−halfLength) to the start of the head.
        pieces.append(box(from: -tip, to: shaftEnd, halfWidth: shaftWidth / 2))
        pieces.append(box(from: shaftEnd, to: firstStepEnd, halfWidth: firstStepWidth / 2))
        pieces.append(box(from: firstStepEnd, to: tip, halfWidth: secondStepWidth / 2))
        return pieces
    }

    /// A flat box spanning x from `from` to `to`, `halfWidth` either side of the needle's axis.
    private static func box(from: Float, to: Float, halfWidth: Float) -> CardPiece {
        CardPiece(centre: SIMD3((from + to) / 2, thickness / 2, 0),
                  halfSize: SIMD3((to - from) / 2, thickness / 2, halfWidth), material: .prop)
    }

    /// The needle's mesh, with light from the normal alone.
    public static func mesh() -> Mesh {
        MeshBuilder.mesh(pieces: pieces(), baker: nil)
    }
}

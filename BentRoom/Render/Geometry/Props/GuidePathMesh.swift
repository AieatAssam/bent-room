import BentWorld

/// The guide's path: a card arrow on the floor that leads through a doorway into the next room. The origin is on
/// the floor at the doorway's middle, and it points along +x.
public enum GuidePathMesh {
    /// It starts this far before the doorway, in metres, at the feet of a player in the middle of the room.
    static let tail: Float = -0.30
    /// Where the head begins and ends: the tip lies beyond the middle of the next room, because a player who holds
    /// the device in front of them sees the floor only from about a metre away. It fits the smallest room, 0.9 m.
    static let neck: Float = 0.52
    static let tip: Float = 0.78
    /// Half the width of the shaft and of the head's base.
    static let shaftHalf: Float = 0.05
    static let headHalf: Float = 0.17
    static let headSteps = 8

    public static func pieces() -> [CardPiece] {
        func strip(from start: Float, to end: Float, half: Float) -> CardPiece {
            CardPiece(centre: SIMD3((start + end) / 2, FloorLayers.guideTop / 2, 0),
                      halfSize: SIMD3((end - start) / 2, FloorLayers.guideTop / 2, half), material: .prop)
        }
        let step = (tip - neck) / Float(headSteps)
        var pieces = [strip(from: tail, to: neck, half: shaftHalf)]
        for index in 0..<headSteps {
            let start: Float = neck + Float(index) * step
            let end: Float = neck + Float(index + 1) * step
            let taper: Float = 1 - (Float(index) + 0.5) / Float(headSteps)
            pieces.append(strip(from: start, to: end, half: headHalf * taper))
        }
        return pieces
    }

    public static func mesh() -> Mesh {
        MeshBuilder.mesh(pieces: pieces(), baker: nil)
    }
}

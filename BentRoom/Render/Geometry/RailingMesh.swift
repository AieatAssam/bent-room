import BentWorld

/// A waist-high railing across the east doorway: a post at each inner side of the opening,
/// and two bars, one at railing height and one at mid height.
public enum RailingMesh {
    /// Half the width of a post, 1.5 cm: a 3 cm card post.
    static let postHalfWidth: Float = 0.015
    /// Thickness of a bar, 3 cm.
    static let barThickness: Float = 0.03

    /// The railing's boxes for the east doorway of `layout`.
    public static func pieces(layout: RoomLayout) -> [CardPiece] {
        let face = Float(layout.halfRoom - layout.halfWall)
        let outer = Float(layout.halfRoom)
        let half = Float(layout.halfDoorway)
        let top = RoomDimensions.railingHeight
        var pieces: [CardPiece] = []
        // The posts stand just inside each jamb, so that they do not cut into the wall.
        for side: Float in [-1, 1] {
            let y = side * (half - postHalfWidth)
            let post = PlanRect(x0: face, x1: outer, y0: y - postHalfWidth, y1: y + postHalfWidth)
            pieces.append(CardPiece.block(post, bottom: 0, top: top, material: .railing))
        }
        let opening = PlanRect(x0: face, x1: outer, y0: -half, y1: half)
        pieces.append(CardPiece.block(opening, bottom: top - barThickness, top: top, material: .railing))
        pieces.append(CardPiece.block(opening, bottom: top / 2 - barThickness / 2,
                                      top: top / 2 + barThickness / 2, material: .railing))
        return pieces
    }

    /// The railing's mesh for the east doorway of `layout`, with light from the normal alone.
    public static func mesh(layout: RoomLayout) -> Mesh {
        MeshBuilder.mesh(pieces: pieces(layout: layout), baker: nil)
    }
}

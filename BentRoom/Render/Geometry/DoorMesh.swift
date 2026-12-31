import BentWorld

/// A shut door filling the east doorway: a slab from the floor to the door height, with two
/// battens raised on its room side so it reads as a door.
public enum DoorMesh {
    /// How far a batten stands proud of the door, 5 mm: visible, but a flat card relief.
    static let battenRelief: Float = 0.005
    /// Thickness of a batten, 3 cm: a card strip.
    static let battenThickness: Float = 0.03
    /// Where the battens sit, as fractions of the door height: a third and two thirds, so they
    /// do not look like a panel.
    static let battenHeights: [Float] = [1.0 / 3, 2.0 / 3]
    /// The battens stop short of the jambs, at 80% of the half-width, so they read as battens.
    static let battenSpan: Float = 0.8

    /// The door's boxes for the east doorway of `layout`.
    public static func pieces(layout: RoomLayout) -> [CardPiece] {
        let face = Float(layout.halfRoom - layout.halfWall)
        let half = Float(layout.halfDoorway)
        let strip = PlanRect(x0: face, x1: Float(layout.halfRoom), y0: -half, y1: half)
        var pieces = [
            CardPiece.block(strip, bottom: 0, top: RoomDimensions.doorHeight, material: .door),
        ]
        let battenRect = PlanRect(x0: face - battenRelief, x1: face,
                                  y0: -half * battenSpan, y1: half * battenSpan)
        for fraction in battenHeights {
            let centre = RoomDimensions.doorHeight * fraction
            pieces.append(CardPiece.block(battenRect, bottom: centre - battenThickness / 2,
                                          top: centre + battenThickness / 2, material: .door))
        }
        return pieces
    }

    /// The door's mesh for the east doorway of `layout`, with light from the normal alone.
    public static func mesh(layout: RoomLayout) -> Mesh {
        MeshBuilder.mesh(pieces: pieces(layout: layout), baker: nil)
    }
}

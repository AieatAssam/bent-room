import BentWorld

/// A sign glyph in two places: raised on the inside of every lintel, centred over its doorway,
/// and large on the floor, its top towards plan north.
public enum SignMesh {
    /// Height of a lintel glyph, 0.30 m. The band over a doorway is 0.8 m tall; the glyph sits at
    /// its bottom, so it stays in view from the next room with the phone held level.
    static let lintelGlyphHeight: Float = 0.30
    /// Gap between the top of the doorway and the bottom of a lintel glyph, 3 cm: the sign sits
    /// as low as it can over the door without touching the frame.
    static let lintelGap: Float = 0.03
    /// Relief of a lintel glyph, 5 mm: a raised card sign.
    static let lintelRelief: Float = 0.005
    /// Relief of the floor glyph: its top is `FloorLayers.signTop`, 2 mm, a marking on the floor.
    static let floorRelief: Float = FloorLayers.signTop
    /// Height of the floor glyph as a fraction of roomSize, 0.55: large enough to read from standing
    /// height on a 20 degree downward view, and clear of the floor border.
    static let floorGlyphFraction: Float = 0.55

    /// The boxes for `glyph` in a room of `layout`.
    public static func pieces(glyph: Glyph, layout: RoomLayout) -> [CardPiece] {
        var pieces: [CardPiece] = []

        // Each lintel's sign is the east one turned. Its right is the viewer's right when they
        // stand inside the room, facing the doorway, and its normal points into the room.
        let lintelFace = Float(layout.halfRoom - layout.halfWall)
        let lintelCentreHeight = RoomDimensions.doorHeight + lintelGap + lintelGlyphHeight / 2
        let lintelWidth = glyph.width(forHeight: lintelGlyphHeight)
        for edge in Edge.allCases {
            let turns = edge.rawValue
            let plan = D4(quarterTurns: turns).apply(Vec2(Double(lintelFace - lintelRelief / 2), 0))
            // Turning a quarter turn anticlockwise in plan is a yaw of +π/2; the east lintel's
            // glyph is at yaw −π/2 so that it reads correctly from inside.
            let yaw = -Float.pi / 2 + Float(turns) * Float.pi / 2
            pieces += glyph.pieces(centre: SIMD3(Float(plan.x), lintelCentreHeight, -Float(plan.y)),
                                   yaw: yaw, width: lintelWidth, height: lintelGlyphHeight,
                                   depth: lintelRelief, lyingFlat: false, material: .sign)
        }

        // The floor glyph lies in the middle of the room, its top towards plan north (−z).
        let floorHeight = Float(layout.roomSize) * floorGlyphFraction
        pieces += glyph.pieces(centre: SIMD3(0, floorRelief / 2, 0), yaw: 0,
                               width: glyph.width(forHeight: floorHeight), height: floorHeight,
                               depth: floorRelief, lyingFlat: true, material: .sign)
        return pieces
    }

    /// The mesh for `glyph` in a room of `layout`, with light from the normal alone.
    public static func mesh(glyph: Glyph, layout: RoomLayout) -> Mesh {
        MeshBuilder.mesh(pieces: pieces(glyph: glyph, layout: layout), baker: nil)
    }
}

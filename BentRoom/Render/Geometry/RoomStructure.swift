import BentWorld

/// The fixed shell of a room (floor, walls, pillars, ceiling with a skylight) and the object
/// hanging in it. Every piece lies inside the room's plan square.
public enum RoomStructure {
    /// All the boxes of one room, in plan view and height, for the given layout and object.
    public static func pieces(layout: RoomLayout, object: ObjectKind) -> [CardPiece] {
        let half = Float(layout.halfRoom)
        let wall = Float(layout.halfWall)
        let pillar = Float(layout.halfPillar)
        let doorway = Float(layout.halfDoorway)
        let top = RoomDimensions.wallHeight

        var pieces: [CardPiece] = [
            .block(PlanRect(x0: -half, x1: half, y0: -half, y1: half),
                   bottom: -RoomDimensions.floorThickness, top: 0, material: .floor),
        ]

        // The east side's wall stubs, lintel and corner pillar. Each side is this turned.
        let eastSide: [(rect: PlanRect, bottom: Float, top: Float, material: Material)] = [
            (rect: PlanRect(x0: half - wall, x1: half, y0: doorway, y1: half - pillar),
             bottom: 0, top: top, material: .wall),
            (rect: PlanRect(x0: half - wall, x1: half, y0: -(half - pillar), y1: -doorway),
             bottom: 0, top: top, material: .wall),
            (rect: PlanRect(x0: half - wall, x1: half, y0: -doorway, y1: doorway),
             bottom: RoomDimensions.doorHeight, top: top, material: .wall),
            (rect: PlanRect(x0: half - pillar, x1: half, y0: half - pillar, y1: half),
             bottom: 0, top: top, material: .pillar),
        ]
        for turns in 0..<4 {
            for item in eastSide {
                pieces.append(.block(item.rect.turned(by: turns), bottom: item.bottom,
                                     top: item.top, material: item.material))
            }
        }

        // The ceiling is four boxes around the skylight hole.
        let hole = RoomDimensions.skylight(layout)
        let aroundHole: [PlanRect] = [
            PlanRect(x0: -half, x1: half, y0: hole.y1, y1: half),
            PlanRect(x0: -half, x1: half, y0: -half, y1: hole.y0),
            PlanRect(x0: -half, x1: hole.x0, y0: hole.y0, y1: hole.y1),
            PlanRect(x0: hole.x1, x1: half, y0: hole.y0, y1: hole.y1),
        ]
        for rect in aroundHole {
            pieces.append(.block(rect, bottom: top, top: top + RoomDimensions.ceilingThickness,
                                 material: .ceiling))
        }

        pieces += object.pieces(layout: layout)
        return pieces
    }
}

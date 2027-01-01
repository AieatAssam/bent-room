import BentWorld

/// The fixed shell of a room (floor, walls, pillars, ceiling with a skylight) and the object
/// hanging in it. Every piece lies inside the room's plan square.
public enum RoomStructure {
    /// All the pieces of one room, in plan view and height, for the given layout and object.
    public static func pieces(layout: RoomLayout, object: ObjectKind) -> [CardPiece] {
        boxes(layout: layout, object: object).map(\.piece)
    }

    /// The same pieces as `pieces`, each with the sides that can never be seen. A side is hidden
    /// only where another piece fills the space beyond it, or where the eye can never reach it: the
    /// floor's underside, and the tops of walls and ceiling, which the ceiling covers.
    public static func boxes(layout: RoomLayout, object: ObjectKind) -> [MeshBox] {
        let half = Float(layout.halfRoom)
        let wall = Float(layout.halfWall)
        let pillar = Float(layout.halfPillar)
        let doorway = Float(layout.halfDoorway)
        let top = RoomDimensions.wallHeight

        var boxes: [MeshBox] = [
            MeshBox(.block(PlanRect(x0: -half, x1: half, y0: -half, y1: half),
                           bottom: -RoomDimensions.floorThickness, top: 0, material: .floor),
                    hidden: [.bottom]),
        ]

        // The east side's wall stubs, lintel and corner pillar. Each side is this turned.
        // A stub's end that meets the corner pillar, and the lintel's ends that meet the stubs, are
        // hidden. Each wall's top is under the ceiling, and its bottom is on the floor.
        let eastSide: [(rect: PlanRect, bottom: Float, top: Float, material: Material, hidden: HiddenFaces)] = [
            (rect: PlanRect(x0: half - wall, x1: half, y0: doorway, y1: half - pillar),
             bottom: 0, top: top, material: .wall, hidden: [.bottom, .top, .north]),
            (rect: PlanRect(x0: half - wall, x1: half, y0: -(half - pillar), y1: -doorway),
             bottom: 0, top: top, material: .wall, hidden: [.bottom, .top, .south]),
            (rect: PlanRect(x0: half - wall, x1: half, y0: -doorway, y1: doorway),
             bottom: RoomDimensions.doorHeight, top: top, material: .wall, hidden: [.top, .north, .south]),
            (rect: PlanRect(x0: half - pillar, x1: half, y0: half - pillar, y1: half),
             bottom: 0, top: top, material: .pillar, hidden: [.bottom, .top]),
        ]
        for turns in 0..<4 {
            for item in eastSide {
                boxes.append(MeshBox(.block(item.rect.turned(by: turns), bottom: item.bottom,
                                            top: item.top, material: item.material),
                                     hidden: item.hidden.turned(by: turns)))
            }
        }

        // The ceiling is four boxes around the skylight hole. Nothing lies above it.
        let hole = RoomDimensions.skylight(layout)
        let aroundHole: [PlanRect] = [
            PlanRect(x0: -half, x1: half, y0: hole.y1, y1: half),
            PlanRect(x0: -half, x1: half, y0: -half, y1: hole.y0),
            PlanRect(x0: -half, x1: hole.x0, y0: hole.y0, y1: hole.y1),
            PlanRect(x0: hole.x1, x1: half, y0: hole.y0, y1: hole.y1),
        ]
        for rect in aroundHole {
            boxes.append(MeshBox(.block(rect, bottom: top, top: top + RoomDimensions.ceilingThickness,
                                        material: .ceiling),
                                 hidden: [.top]))
        }

        boxes += object.pieces(layout: layout).map { MeshBox($0) }
        return boxes
    }
}

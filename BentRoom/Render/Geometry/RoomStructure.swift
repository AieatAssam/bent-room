import BentWorld

/// The fixed shell of a room (floor, walls, pillars, ceiling with a skylight) and the object
/// hanging in it. Every piece lies inside the room's plan square.
public enum RoomStructure {
    /// Width of the border round the floor, 10 cm: measured in from the inside face of the walls.
    static let borderWidth: Float = 0.10

    /// The border round the floor, in the wall tone and 1 mm above the floor: the ring between the
    /// walls and a square 10 cm inside them. It is cut where each doorway is, so the threshold
    /// stays floor. Its corners are drawn too, though the pillars cover most of them.
    public static func floorBorder(layout: RoomLayout) -> [CardPiece] {
        let inner = Float(layout.halfRoom - 2 * layout.halfWall)
        let outer = inner - borderWidth
        let doorway = Float(layout.halfDoorway)
        // The middle of the east side and the north-east corner. Turned four ways, they tile the ring
        // with no overlap.
        let bases = [PlanRect(x0: outer, x1: inner, y0: -outer, y1: outer),
                     PlanRect(x0: outer, x1: inner, y0: outer, y1: inner)]
        let eastThreshold = PlanRect(x0: outer, x1: inner, y0: -doorway, y1: doorway)
        var pieces: [CardPiece] = []
        for turns in 0..<4 {
            for base in bases {
                var strips = [base.turned(by: turns)]
                for gap in 0..<4 {
                    strips = strips.flatMap { subtracting(eastThreshold.turned(by: gap), from: $0) }
                }
                for strip in strips {
                    pieces.append(.block(strip, bottom: 0, top: FloorLayers.borderTop, material: .wall))
                }
            }
        }
        return pieces
    }

    /// The parts of `rect` outside `hole`, as up to four rectangles that do not overlap.
    static func subtracting(_ hole: PlanRect, from rect: PlanRect) -> [PlanRect] {
        let cut = PlanRect(x0: max(rect.x0, hole.x0), x1: min(rect.x1, hole.x1),
                           y0: max(rect.y0, hole.y0), y1: min(rect.y1, hole.y1))
        guard cut.x0 < cut.x1, cut.y0 < cut.y1 else { return [rect] }
        var parts: [PlanRect] = []
        if rect.y0 < cut.y0 { parts.append(PlanRect(x0: rect.x0, x1: rect.x1, y0: rect.y0, y1: cut.y0)) }
        if cut.y1 < rect.y1 { parts.append(PlanRect(x0: rect.x0, x1: rect.x1, y0: cut.y1, y1: rect.y1)) }
        if rect.x0 < cut.x0 { parts.append(PlanRect(x0: rect.x0, x1: cut.x0, y0: cut.y0, y1: cut.y1)) }
        if cut.x1 < rect.x1 { parts.append(PlanRect(x0: cut.x1, x1: rect.x1, y0: cut.y0, y1: cut.y1)) }
        return parts
    }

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
        pieces += floorBorder(layout: layout)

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

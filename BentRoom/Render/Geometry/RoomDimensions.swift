import BentWorld

/// Fixed sizes of a room's shell. Heights are in metres above the floor.
public enum RoomDimensions {
    /// Wall height, 2.8 m: the hanging object reaches down to `objectClearance`, and the ceiling sits above it.
    public static let wallHeight: Float = 2.8
    /// Doorway height, 2.0 m: leaves a taller band over each door for the lintel sign, and low
    /// enough that the sign can be seen from the next room with the phone held level.
    public static let doorHeight: Float = 2.0
    /// Floor slab thickness, 2 cm: reads as cut card and is too thin to trip on.
    public static let floorThickness: Float = 0.02
    /// Ceiling thickness, 2 cm: the same card as the floor.
    public static let ceilingThickness: Float = 0.02
    /// Skylight centre as fractions of roomSize: 0.12 east and 0.08 north of the room's centre.
    /// Off-centre, so that a mirrored room looks different.
    public static let skylightCentreFraction = Vec2(0.12, 0.08)
    /// Skylight size as fractions of roomSize: 0.36 along x and 0.28 along y. Not square on
    /// purpose, so the opening has a direction.
    public static let skylightSizeFraction = Vec2(0.36, 0.28)
    /// Railing height, 0.95 m: waist high, as the brief's railings are (section 7).
    public static let railingHeight: Float = 0.95
    /// Lowest point of the hanging object above the floor, 1.8 m: clear of a phone held at chest or
    /// eye height, and low enough to be in view from the next room with the phone held level.
    public static let objectClearance: Float = 1.8
    /// Gap between the top of the hanging object and the ceiling, 2 cm: keeps the object's top
    /// faces from fighting the ceiling's underside, and it still reads as hung.
    public static let objectGap: Float = 0.02

    /// The skylight hole in plan view, in metres.
    static func skylight(_ layout: RoomLayout) -> PlanRect {
        let size = Float(layout.roomSize)
        let cx = Float(skylightCentreFraction.x) * size
        let cy = Float(skylightCentreFraction.y) * size
        let sx = Float(skylightSizeFraction.x) * size
        let sy = Float(skylightSizeFraction.y) * size
        return PlanRect(x0: cx - sx / 2, x1: cx + sx / 2, y0: cy - sy / 2, y1: cy + sy / 2)
    }

    /// A grid of `perSide` by `perSide` points across the skylight opening, at ceiling height.
    static func skylightSamples(_ layout: RoomLayout, perSide: Int) -> [SIMD3<Float>] {
        let hole = skylight(layout)
        var samples: [SIMD3<Float>] = []
        for i in 0..<perSide {
            for j in 0..<perSide {
                let x = hole.x0 + (Float(i) + 0.5) / Float(perSide) * (hole.x1 - hole.x0)
                let y = hole.y0 + (Float(j) + 0.5) / Float(perSide) * (hole.y1 - hole.y0)
                samples.append(SIMD3(x, wallHeight, -y))
            }
        }
        return samples
    }

    /// The point on the floor directly under the centre of the skylight.
    static func skylightCentreOnFloor(_ layout: RoomLayout) -> SIMD3<Float> {
        let hole = skylight(layout)
        return SIMD3((hole.x0 + hole.x1) / 2, 0, -((hole.y0 + hole.y1) / 2))
    }
}

/// A rectangle in plan view (x east, y north), in metres.
struct PlanRect: Hashable, Sendable {
    var x0: Float
    var x1: Float
    var y0: Float
    var y1: Float

    /// The bounding rectangle of this one turned by `quarterTurns` anticlockwise quarter turns.
    func turned(by quarterTurns: Int) -> PlanRect {
        let turn = D4(quarterTurns: quarterTurns)
        let corners = [Vec2(Double(x0), Double(y0)), Vec2(Double(x1), Double(y0)),
                       Vec2(Double(x0), Double(y1)), Vec2(Double(x1), Double(y1))].map { turn.apply($0) }
        return PlanRect(x0: Float(corners.map(\.x).min()!), x1: Float(corners.map(\.x).max()!),
                        y0: Float(corners.map(\.y).min()!), y1: Float(corners.map(\.y).max()!))
    }
}

import BentWorld
import Foundation

/// The large object that hangs from a room's ceiling. Eight shapes, each asymmetric under
/// both mirror flips, so a mirrored room can be told from the original (level 2).
public enum ObjectKind: Int, CaseIterable, Sendable {
    /// A row of four blocks, each lower than the one before, falling towards the east.
    case stair
    /// An inverted arch with one leg longer than the other.
    case arch
    /// A stem with an off-centre bar and a short hanging foot.
    case cross
    /// Four posts at the corners, the north-east one longer, with a rail along the north side.
    case fourPosts
    /// Two rails and three rungs, hung as a vertical plane.
    case ladder
    /// Three towers of three different heights.
    case towers
    /// Six steps round a circle, each lower than the last.
    case spiral
    /// An L-shaped screen with a short fin.
    case lScreen

    /// The plan is drawn in units of 0.3 × roomSize. A part reaching one unit from the centre
    /// stays within 0.3 × roomSize, so every object fits in the central square and spans 0.3 to
    /// 0.6 × roomSize.
    static let unitFraction: Float = 0.3

    /// One box of the object, in plan units, with its height as metres of drop below the top.
    struct Part {
        let u: Float
        let v: Float
        let halfU: Float
        let halfV: Float
        let topDrop: Float
        let bottomDrop: Float
    }

    private static func part(_ u: Float, _ v: Float, _ halfU: Float, _ halfV: Float,
                             _ topDrop: Float, _ bottomDrop: Float) -> Part {
        Part(u: u, v: v, halfU: halfU, halfV: halfV, topDrop: topDrop, bottomDrop: bottomDrop)
    }

    /// The deepest any box hangs below the top, 0.98 m, so that the lowest point is
    /// `objectClearance` (1.8 m) above the floor. Each object has a box that reaches this depth.
    static let deepest: Float = RoomDimensions.wallHeight - RoomDimensions.objectGap - RoomDimensions.objectClearance

    /// The boxes. The lowest point of every object is `objectClearance` above the floor.
    private var parts: [Part] {
        let d = ObjectKind.deepest
        switch self {
        case .stair:
            return (0..<4).map { i in
                ObjectKind.part(-0.75 + 0.5 * Float(i), 0.2, 0.25, 0.25, 0, d * Float(i + 1) / 4)
            }
        case .arch:
            return [
                ObjectKind.part(0, 0.2, 0.7, 0.07, 0, 0.1),
                ObjectKind.part(-0.7, 0.2, 0.07, 0.07, 0.1, 0.6),
                ObjectKind.part(0.7, 0.2, 0.07, 0.07, 0.1, d),
            ]
        case .cross:
            return [
                ObjectKind.part(-0.15, 0, 0.07, 0.9, 0, d),
                ObjectKind.part(0.1, 0.3, 0.75, 0.07, 0, 0.2),
                ObjectKind.part(0.5, -0.6, 0.1, 0.1, 0.2, 0.5),
            ]
        case .fourPosts:
            return [
                ObjectKind.part(-0.6, -0.6, 0.07, 0.07, 0, 0.4),
                ObjectKind.part(0.6, -0.6, 0.07, 0.07, 0, 0.4),
                ObjectKind.part(0.6, 0.6, 0.07, 0.07, 0, d),
                ObjectKind.part(-0.6, 0.6, 0.07, 0.07, 0, 0.4),
                ObjectKind.part(0, 0.6, 0.6, 0.05, 0, 0.1),
            ]
        case .ladder:
            return [
                ObjectKind.part(-0.6, 0.3, 0.05, 0.05, 0, d),
                ObjectKind.part(0.4, 0.3, 0.05, 0.05, 0, d),
                ObjectKind.part(-0.1, 0.3, 0.5, 0.04, 0.2, 0.24),
                ObjectKind.part(-0.1, 0.3, 0.5, 0.04, 0.4, 0.44),
                ObjectKind.part(-0.1, 0.3, 0.5, 0.04, 0.6, 0.64),
            ]
        case .towers:
            return [
                ObjectKind.part(-0.4, -0.3, 0.2, 0.2, 0, d),
                ObjectKind.part(0.4, 0.35, 0.15, 0.15, 0, 0.35),
                ObjectKind.part(0.45, -0.45, 0.12, 0.12, 0, 0.6),
            ]
        case .spiral:
            return (0..<6).map { k in
                let angle = Float(k) * Float.pi / 3
                return ObjectKind.part(0.5 * Float(cos(Double(angle))), 0.5 * Float(sin(Double(angle))),
                                       0.14, 0.14, 0, d * Float(k + 1) / 6)
            }
        case .lScreen:
            return [
                ObjectKind.part(0.1, -0.6, 0.8, 0.05, 0, d),
                ObjectKind.part(-0.7, 0, 0.05, 0.55, 0, 0.5),
                ObjectKind.part(-0.6, -0.5, 0.1, 0.1, 0, 0.3),
            ]
        }
    }

    /// The object's boxes for a room of `layout`, hung just below the ceiling.
    public func pieces(layout: RoomLayout) -> [CardPiece] {
        let scale = Float(layout.roomSize) * ObjectKind.unitFraction
        let top = RoomDimensions.wallHeight - RoomDimensions.objectGap
        return parts.map { part in
            CardPiece.block(
                PlanRect(x0: (part.u - part.halfU) * scale, x1: (part.u + part.halfU) * scale,
                         y0: (part.v - part.halfV) * scale, y1: (part.v + part.halfV) * scale),
                bottom: top - part.bottomDrop, top: top - part.topDrop, material: .object)
        }
    }
}

import BentWorld
import Foundation

/// A shut door filling the east doorway: a leaf set back inside the wall, with two battens, a
/// diagonal brace and a handle on its room side, so it reads as a door and not a blank wall.
public enum DoorMesh {
    /// How far the leaf is set back from each face of the wall, 2 cm: the leaf is never coplanar
    /// with the railing drawn in the same opening.
    static let leafSetBack: Float = 0.02
    /// How far the trim stands proud of the leaf, 2 cm: the battens, brace and handle are raised
    /// on the room side.
    static let trimRelief: Float = 0.02
    /// Height of a batten, 8 cm: a card strip across the door.
    static let battenWidth: Float = 0.08
    /// Where the battens sit, as fractions of the door height: a third and two thirds, so they
    /// do not look like a panel.
    static let battenHeights: [Float] = [1.0 / 3, 2.0 / 3]
    /// The battens stop short of the jambs, at 80% of the half-width, so they read as battens.
    static let battenSpan: Float = 0.8
    /// Width of the diagonal brace, 4 cm: half a batten.
    static let braceWidth: Float = 0.04
    /// Margin between the brace's ends and the door's top, bottom and jambs, 10 cm.
    static let braceInset: Float = 0.10
    /// Height of the handle's centre, at half the door height, 1.0 m.
    static let handleHeight: Float = RoomDimensions.doorHeight / 2
    /// Size of the handle: 4 cm across and 10 cm tall.
    static let handleWidth: Float = 0.04
    static let handleLength: Float = 0.10
    /// Position of the handle across the door, as a fraction of the half-width: towards the north jamb.
    static let handleSpan: Float = 0.6

    /// The door's upright boxes for the east doorway of `layout`: all of it but the brace.
    public static func pieces(layout: RoomLayout) -> [CardPiece] {
        let wallFace = Float(layout.halfRoom - layout.halfWall)
        let wallOuter = Float(layout.halfRoom)
        let leafRoomFace = wallFace + leafSetBack
        let leafOuterFace = wallOuter - leafSetBack
        let half = Float(layout.halfDoorway)

        var pieces = [
            CardPiece.block(PlanRect(x0: leafRoomFace, x1: leafOuterFace, y0: -half, y1: half),
                            bottom: 0, top: RoomDimensions.doorHeight, material: .door),
        ]

        // The trim stands proud of the leaf, so its room-side face is trimRelief in front of it.
        let trimFace = leafRoomFace - trimRelief
        for fraction in battenHeights {
            let centre = RoomDimensions.doorHeight * fraction
            let rect = PlanRect(x0: trimFace, x1: leafRoomFace,
                                y0: -half * battenSpan, y1: half * battenSpan)
            pieces.append(CardPiece.block(rect, bottom: centre - battenWidth / 2,
                                          top: centre + battenWidth / 2, material: .doorTrim))
        }

        let handle = PlanRect(x0: trimFace, x1: leafRoomFace,
                              y0: half * handleSpan - handleWidth / 2, y1: half * handleSpan + handleWidth / 2)
        pieces.append(CardPiece.block(handle, bottom: handleHeight - handleLength / 2,
                                      top: handleHeight + handleLength / 2, material: .railing))
        return pieces
    }

    /// The brace, from the lower corner by the south jamb to the upper corner by the north jamb: an upright
    /// strip about its own middle, and the angle that leans it into place. Card boxes turn only about the
    /// vertical, so the lean is given to the finished mesh.
    static func brace(layout: RoomLayout) -> (strip: CardPiece, lean: Float) {
        let trimFace = Float(layout.halfRoom - layout.halfWall) + leafSetBack - trimRelief
        let across = Float(layout.halfDoorway) * battenSpan * 2
        let up = RoomDimensions.doorHeight - 2 * braceInset
        let length = (across * across + up * up).squareRoot()
        let strip = CardPiece(centre: SIMD3(trimFace + trimRelief / 2, RoomDimensions.doorHeight / 2, 0),
                              halfSize: SIMD3(trimRelief / 2, length / 2, braceWidth / 2), material: .doorTrim)
        return (strip, Float(atan2(Double(across), Double(up))))
    }

    /// The door's mesh for the east doorway of `layout`, with light from the normal alone.
    public static func mesh(layout: RoomLayout) -> Mesh {
        var mesh = MeshBuilder.mesh(pieces: pieces(layout: layout), baker: nil)
        let (strip, lean) = brace(layout: layout)
        var leaning = MeshBuilder.mesh(pieces: [strip], baker: nil)
        let c = Float(cos(Double(lean))), s = Float(sin(Double(lean)))
        for index in leaning.vertices.indices {
            // A turn about the axis through the leaf: the top goes north, which is −z.
            let offset = leaning.vertices[index].position - strip.centre
            leaning.vertices[index].position = strip.centre
                + SIMD3(offset.x, offset.y * c + offset.z * s, offset.z * c - offset.y * s)
        }
        let first = UInt32(mesh.vertices.count)
        mesh.vertices += leaning.vertices
        mesh.indices += leaning.indices.map { $0 + first }
        return mesh
    }
}

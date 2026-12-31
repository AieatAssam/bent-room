import Foundation
import BentWorld

/// The route walked through the level 3 rooms, laid as thread (brief, section 6).
///
/// Each piece is one visit to a room: from the doorway it was entered by, to the doorway it was
/// left by, or to the player while they are still in it. Walking back through the doorway the
/// player just came in by takes the last piece away, so the thread rewinds.
struct ThreadTrail: Sendable {
    /// One physical doorway, named by the two cells it joins, in the order they were crossed.
    struct Doorway: Hashable, Sendable {
        let from: GridCell
        let to: GridCell

        /// The same doorway, walked the other way.
        var reversed: Doorway { Doorway(from: to, to: from) }
    }

    struct Piece: Sendable {
        let room: RoomID
        let from: Vec2
        var to: Vec2
        /// The doorway this visit was entered by. Nil for the room the player began in.
        let entered: Doorway?

        /// The strip on the floor from `from` to `to`. The mesh runs from the origin to (1, 0).
        var transform: Mat4 {
            let delta = to - from
            return Mat4.translation(SIMD3(Float(from.x), 0, Float(-from.y)))
                * Mat4.rotationY(Float(atan2(delta.y, delta.x)))
                * Mat4.scale(SIMD3(Float(delta.length), 1, 1))
        }
    }

    /// The visits on the current route, oldest first. Never empty.
    private(set) var pieces: [Piece]

    init(room: RoomID, at point: Vec2) {
        pieces = [Piece(room: room, from: point, to: point, entered: nil)]
    }

    /// Moves the end of the latest visit to where the player is now.
    mutating func move(to point: Vec2) {
        pieces[pieces.count - 1].to = point
    }

    /// The player walked through `doorway` into `room`. `leaving` and `arriving` are the doorway's
    /// midpoints, in the coordinates of the room left and the room entered.
    mutating func cross(_ doorway: Doorway, into room: RoomID, leaving: Vec2, arriving: Vec2) {
        if let last = pieces.last, let entered = last.entered, entered == doorway.reversed {
            pieces.removeLast()
            return
        }
        pieces[pieces.count - 1].to = leaving
        pieces.append(Piece(room: room, from: arriving, to: arriving, entered: doorway))
    }
}

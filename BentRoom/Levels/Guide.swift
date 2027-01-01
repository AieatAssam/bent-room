import BentRender
import BentWorld
import Foundation

/// The one thing the player should reach next. The arrow points at it, and the objective's words name it.
public enum GuideTarget: Hashable, Sendable {
    /// Walk through the doorway in this physical edge of the cell the player is in.
    case doorway(Edge)
    /// Walk up to the object standing at this point, in play-area coordinates.
    case object(Vec2)
}

/// Showing the way: the "Show way" button, and the guide, which starts a level with the way shown.
extension GameSession {
    /// How high the tip of the marker hangs, in metres: over the key on its stand, and low enough to be in the
    /// picture of a player who stands an arm's length away. Our choice.
    static let markerHeight = 1.20
    /// The marker rises and falls by this much either way, in metres, once in `markerTime` seconds: enough to
    /// catch the eye, too slow to hurry anyone. Our choice.
    static let markerSwing = 0.03
    static let markerTime = 1.6
    /// Nearer to an object than this, in metres, its marker goes: the object is in hand's reach, and the marker
    /// would cover it. Our choice.
    static let markerNear = 0.25
    /// How far inside a doorway its marker hangs, in metres, so that the whole of it is in this room. Our choice.
    static let doorwayMarkInset = 0.10
    /// Nearer to a doorway than this, in metres, the way is straight through it: the direction to its middle
    /// would swing about with every sway. Our choice.
    static let doorwayNear = 0.25

    /// What the player should reach next, or nil when there is nowhere to go: the lantern is put down where the
    /// player stands, and free wandering has no goal. It is worked out whether or not the way is shown.
    var guideTarget: GuideTarget? {
        guard mode == .story, let state else { return nil }
        switch objective {
        case .putDownLantern, .wander:
            return nil
        case .findLantern:
            guard let lantern else { return nil }
            if state.cell == lantern.cell {
                return doorway(from: state) { $0.cell != lantern.cell }
            }
            return .object(playPoint(lantern.position, in: state))
        case .pickUpKey:
            return .object(playPoint(keyPosition, in: state))
        case .openLock, .retryLock:
            return .object(playPoint(lockPosition, in: state))
        case .passMirror:
            return doorway(from: state) { $0.mirrored != state.mirrored }
        case .circlePillar:
            return pillar.map { pillar in
                .doorway(PillarRing.nextDoor(round: pillar, in: state.cell, cellSize: area.cellSize,
                                             arrival: circuit.lastDoor?.opposite))
            }
        case .findBeacon:
            guard let beaconRoom else { return nil }
            return doorway(from: state) { $0.room == beaconRoom }
        case .returnHome:
            let home = homeRoom
            return doorway(from: state) { $0.room == home }
        }
    }

    /// The first doorway on the shortest route from `state` to `goal`.
    private func doorway(from state: PlayerState, to goal: (PlayerState) -> Bool) -> GuideTarget? {
        RoutePlanner.route(from: state, in: graph, grid: area.grid, to: goal)?.first.map(GuideTarget.doorway)
    }

    /// A point in the coordinates of the room the player is in, in play-area coordinates.
    private func playPoint(_ point: Vec2, in state: PlayerState) -> Vec2 {
        area.centre(of: state.cell) + state.pose.apply(point)
    }

    /// The unit vector from the player towards `target`.
    func direction(to target: GuideTarget) -> Vec2? {
        guard let state else { return nil }
        let point: Vec2
        switch target {
        case .doorway(let edge):
            point = area.centre(of: state.cell) + area.layout.doorwayCentre(edge)
            if (point - position).length < GameSession.doorwayNear { return edge.direction }
        case .object(let place):
            point = place
        }
        let towards = point - position
        guard towards.length > 0 else { return nil }
        return towards * (1 / towards.length)
    }

    /// The marker hung over `target`. It is drawn only in the room the player is in, because in another copy of
    /// the room it would point at something else.
    func marker(over target: GuideTarget) -> Prop? {
        guard let state else { return nil }
        let point: Vec2
        switch target {
        case .doorway(let edge):
            point = edge.direction * (area.layout.halfRoom - GameSession.doorwayMarkInset)
        case .object(let place):
            guard (place - position).length >= GameSession.markerNear else { return nil }
            point = place - area.centre(of: state.cell)
        }
        let place = state.pose.inverse.apply(point)
        let height = GameSession.markerHeight + GameSession.markerSwing * sin(2 * .pi * clock / GameSession.markerTime)
        return Prop(mesh: PropKeys.guideMarker, room: state.room,
                    transform: .translation(SIMD3(Float(place.x), Float(height), Float(-place.y))),
                    shown: .onlyInEyeRoom)
    }
}

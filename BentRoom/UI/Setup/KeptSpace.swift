import BentAR

/// The square placed in this AR world, with the ground it was found on. It stays valid while the world
/// does, so a level can be played on it without placing it again.
public struct KeptSpace: Sendable {
    public let square: PlacedSquare
    public let floor: FloorEstimate

    public init(square: PlacedSquare, floor: FloorEstimate) {
        self.square = square
        self.floor = floor
    }
}

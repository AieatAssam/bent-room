import BentAR

/// The space measured in this AR world, with the floor it was found on. It stays valid while the world
/// does, so a level can be played on it without measuring again.
public struct KeptSpace: Sendable {
    public let measured: MeasuredSpace
    public let floor: FloorEstimate

    public init(measured: MeasuredSpace, floor: FloorEstimate) {
        self.measured = measured
        self.floor = floor
    }
}

import BentWorld

/// Converts between device plan positions (metres) and play-area coordinates.
/// The play area's south-west corner is the origin, and its axes are the placed square's.
public struct PlayFrame: Equatable, Sendable {
    /// Where the play area's south-west corner sits, in device plan coordinates.
    public let origin: Vec2
    /// The play area's x axis, in device plan coordinates.
    public let axisU: Vec2
    /// The play area's y axis, in device plan coordinates.
    public let axisV: Vec2

    public init(origin: Vec2, axisU: Vec2, axisV: Vec2) {
        self.origin = origin
        self.axisU = axisU
        self.axisV = axisV
    }

    /// The play-area position of a device plan position.
    public func toPlayArea(_ world: Vec2) -> Vec2 {
        let offset = world - origin
        return Vec2(offset.dot(axisU), offset.dot(axisV))
    }

    /// The device plan position of a play-area position.
    public func toWorld(_ local: Vec2) -> Vec2 {
        origin + axisU * local.x + axisV * local.y
    }
}

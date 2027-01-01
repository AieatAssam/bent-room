import BentWorld
import Foundation

/// The way the device faces, without the tremble of the hand that holds it. Two metres away, a tremble of one
/// degree moves the square's far edge by 3 cm. It follows the newest heading round the circle, the short way,
/// and closes most of the distance in a tenth of a second, so a turn is not felt to lag.
public struct SmoothedHeading: Sendable {
    /// The time in which the distance to the newest heading shrinks to about a third. Our choice.
    static let timeConstant = 0.1

    /// The smoothed unit direction, or nil before the first heading.
    public private(set) var value: Vec2?
    private var lastTime = 0.0

    public init() {}

    /// Takes the unit direction `heading`, seen at pose time `time` in seconds.
    public mutating func update(_ heading: Vec2, at time: Double) {
        defer { lastTime = time }
        guard let value else {
            self.value = heading
            return
        }
        let share = 1 - exp(-max(time - lastTime, 0) / SmoothedHeading.timeConstant)
        let turn = atan2(value.cross(heading), value.dot(heading)) * share
        let angle = atan2(value.y, value.x) + turn
        self.value = Vec2(cos(angle), sin(angle))
    }
}

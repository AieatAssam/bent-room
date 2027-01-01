import BentWorld

/// The play-area setup: the level's square lies on the ground in front of the player and turns with them, they
/// place it, and they say it is clear. The UI drives it and feeds it where the player stands and faces. It
/// holds no ARKit types.
public struct SetupFlow: Sendable {
    public enum State: Equatable, Sendable {
        /// The square follows the player.
        case aiming
        /// The square is fixed to the ground. Waiting for the player to say it is clear.
        case placed(PlacedSquare)
        /// The player has said the square is clear, and the level can start.
        case ready(PlacedSquare)
    }

    public private(set) var state: State
    private let level: LevelKind
    /// The size of a cell in tenths of a metre, which is the step the player changes it by. A whole number, so
    /// that no number of steps drifts from the sizes the level allows.
    private var cellTenths: Int
    private let cellTenthsRange: ClosedRange<Int>
    /// Where the player stands and the way they face, while the square follows them. Nil before the first pose.
    private var stance: (position: Vec2, heading: Vec2)?

    /// Starts with the square at the level's starting size. A square kept from an earlier level in the same AR
    /// world is shown as placed when the level fits in it.
    public init(level: LevelKind, kept: PlacedSquare? = nil) {
        self.level = level
        let sizes = level.cellRange
        cellTenthsRange = Int((sizes.lowerBound * 10).rounded())...Int((sizes.upperBound * 10).rounded())
        cellTenths = Int((level.startingCell * 10).rounded())
        if let kept, playArea(for: level, in: kept) != nil {
            state = .placed(kept)
        } else {
            state = .aiming
        }
    }

    /// The length of the square's edge while the player aims it, in metres.
    public var side: Double { Double(level.gridSide * cellTenths) / 10 }

    /// The square where it is now, or nil while there is no pose to aim it from.
    public var square: PlacedSquare? {
        switch state {
        case .aiming:
            stance.map { PlacedSquare(nearEdgeMiddle: $0.position, heading: $0.heading, side: side) }
        case .placed(let square), .ready(let square):
            square
        }
    }

    /// The player stands at `position` and faces `heading`, a unit vector. Only moves the square while aiming.
    public mutating func aim(from position: Vec2, heading: Vec2) {
        guard state == .aiming else { return }
        stance = (position, heading)
    }

    public var canShrink: Bool { state == .aiming && cellTenths > cellTenthsRange.lowerBound }
    public var canGrow: Bool { state == .aiming && cellTenths < cellTenthsRange.upperBound }

    /// Makes each cell a step smaller, down to the level's smallest.
    public mutating func shrink() {
        guard canShrink else { return }
        cellTenths -= 1
    }

    /// Makes each cell a step larger, up to the level's largest.
    public mutating func grow() {
        guard canGrow else { return }
        cellTenths += 1
    }

    /// Fixes the square to the ground exactly where it is. Only has an effect while aiming, once there is a pose.
    public mutating func place() {
        guard state == .aiming, let square else { return }
        state = .placed(square)
    }

    /// The player says the square is clear. Only has an effect once it is placed.
    public mutating func confirmClear() {
        guard case .placed(let square) = state else { return }
        state = .ready(square)
    }

    /// Lets the square follow the player again, from the next `aim`. The size the player chose stays.
    public mutating func moveIt() {
        state = .aiming
        stance = nil
    }
}

/// The one passing line over the rooms when they first show. Lines come one after another, never together,
/// and none shows while a game message or a safety notice is up. A line's time counts only while it is on
/// the screen, in pose time, so an interruption does not use it up.
public struct PassingLine: Equatable {
    public enum Line: Equatable {
        /// Loop only: the figure ahead is the player, seen from behind.
        case fromBehind
        /// Until the player has held the screen once.
        case holdToPeek
        /// In every wandering level, before the hold hint: there is nothing to find.
        case wander

        var seconds: Double {
            switch self {
            case .fromBehind: PassingLine.fromBehindSeconds
            case .holdToPeek: PassingLine.holdToPeekSeconds
            case .wander: PassingLine.wanderSeconds
            }
        }
    }

    /// How long "That's you, from behind." stays up. Our choice.
    public static let fromBehindSeconds = 4.0
    /// How long "Hold the screen to see the real world" stays up. Our choice.
    public static let holdToPeekSeconds = 5.0
    /// How long "Nothing to find, just rooms to walk." stays up. Our choice, the same as the figure's line.
    public static let wanderSeconds = 4.0

    /// Lines not yet shown, in order.
    private var waiting: [Line]
    /// The line being shown, or waiting for the screen to clear. Nil between lines.
    private var current: Line?
    /// Seconds the current line has been on the screen.
    private var elapsed = 0.0
    /// The pose time of the last update, or nil before the first.
    private var lastTime: Double?
    /// The line on the screen now, or nil while a notice or a message is up, or when no line is left.
    public private(set) var visible: Line?

    public init(_ lines: [Line]) {
        waiting = lines
    }

    /// Moves to the pose at `time`, in seconds. `blocked` is true while a game message or a notice is up.
    public mutating func update(time: Double, blocked: Bool) {
        let step = lastTime.map { max(0, time - $0) } ?? 0
        lastTime = time
        if visible != nil {
            elapsed += step
        }
        if let current, elapsed >= current.seconds {
            self.current = nil
            elapsed = 0
        }
        if current == nil, !blocked, !waiting.isEmpty {
            current = waiting.removeFirst()
            elapsed = 0
        }
        visible = blocked ? nil : current
    }

    /// Drops `line` for good: it is not shown now or later.
    public mutating func retire(_ line: Line) {
        waiting.removeAll { $0 == line }
        if current == line {
            current = nil
            elapsed = 0
            visible = nil
        }
    }
}

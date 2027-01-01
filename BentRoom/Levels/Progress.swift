import BentAR

/// What the player has finished. Stored between launches by the app.
public struct Progress: Codable, Hashable, Sendable {
    public private(set) var completed: Set<Int>

    public init() {
        completed = []
    }

    public func hasCompleted(_ level: LevelKind) -> Bool {
        completed.contains(level.rawValue)
    }

    public mutating func complete(_ level: LevelKind) {
        completed.insert(level.rawValue)
    }

    /// Finishing level 3 unlocks free wandering in all three levels (brief, section 6).
    public var wanderingUnlocked: Bool {
        hasCompleted(.bent)
    }
}

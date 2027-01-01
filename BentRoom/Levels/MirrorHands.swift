import BentWorld

/// Mirror Hands: the live camera feed flipped, shown while the player stands still (brief, section 6).
///
/// Flipping the camera also reverses apparent motion, so the mirror is only comfortable when the
/// player is not walking. The mirror drops as soon as they move and stays down until it is started again.
public struct MirrorHands: Sendable {
    /// How far the player may drift from where the mirror started, in metres. Less than this is sway
    /// and hand shake. More is walking, which a flipped view cannot follow.
    public static let stationaryRadius = 0.3

    /// Whether the feed is flipped right now.
    public private(set) var flipped = false
    private var origin = Vec2.zero

    public init() {}

    /// Flips the feed, and remembers where the player stands.
    public mutating func start(at position: Vec2) {
        origin = position
        flipped = true
    }

    /// Reports the player's position. Returns whether the feed is still flipped.
    public mutating func update(position: Vec2) -> Bool {
        if flipped, (position - origin).length > MirrorHands.stationaryRadius {
            flipped = false
        }
        return flipped
    }

    /// Restores the normal view.
    public mutating func stop() {
        flipped = false
    }
}

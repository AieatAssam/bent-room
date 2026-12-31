/// How visible the virtual rooms are. The live camera takes over as the player nears the edge or
/// the phone asks for it, so the rooms fade to match the camera blend.
public struct RoomFade: Sendable {
    /// The time a full fade takes, in seconds of pose time. Brief section 7 fades the rooms at the
    /// boundary; this quarter second is quick enough to feel like a fade, slow enough not to flicker.
    /// Our choice.
    public static let duration = 0.25

    /// The opacity now, from 0 (only the live camera) to 1 (only the virtual rooms).
    public private(set) var opacity = 1.0
    /// The pose time of the last update, or nil before the first.
    private var lastTime: Double?

    public init() {}

    /// Moves the opacity towards `1 - cameraBlend` by at most the step that the pose time allows. The
    /// first update sets it at once, since there is no earlier state to fade from. A cut sets it to 0
    /// at once. Repeated times move nothing, and a large step reaches the target without overshoot.
    @discardableResult
    public mutating func update(cameraBlend: Double, time: Double, cut: Bool) -> Double {
        let target = 1 - min(max(cameraBlend, 0), 1)
        defer { lastTime = time }
        guard let previous = lastTime else {
            opacity = cut ? 0 : target
            return opacity
        }
        if cut {
            opacity = 0
            return opacity
        }
        let step = max(time - previous, 0) / RoomFade.duration
        opacity = opacity < target ? min(opacity + step, target) : max(opacity - step, target)
        return opacity
    }
}

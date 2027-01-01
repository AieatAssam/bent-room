/// How long the camera has been relocalising without a break, in pose time. After a call or an app switch
/// ARKit looks for the old world again, which needs the camera pointed back where it was. If that takes
/// too long, the player is offered to place the square again.
public struct RelocalisingWatch: Sendable {
    /// Relocalising for this long, without a break, offers "Place again". Our choice.
    public static let offerAfter = 10.0

    /// The pose time at which the current relocalising began, or nil when tracking is not relocalising.
    private var since: Double?

    public init() {}

    /// Judges one pose. Returns true once the relocalising has gone on for `offerAfter` seconds.
    public mutating func update(_ tracking: TrackingQuality, at time: Double) -> Bool {
        guard tracking == .lost(.relocalising) else {
            since = nil
            return false
        }
        let start = since ?? time
        since = start
        return time - start >= RelocalisingWatch.offerAfter
    }
}

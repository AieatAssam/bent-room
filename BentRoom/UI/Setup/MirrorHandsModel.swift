#if canImport(CoreVideo) && canImport(CoreGraphics)
import BentAR
import BentLevels
import BentRender
import BentWorld
import CoreGraphics
import Observation

/// The Mirror Hands screen: the live camera, flipped, while the player stands still. The flip starts
/// once tracking is normal, and drops when the player walks or tracking is lost. It comes back only
/// when the player asks for it, and only while tracking is normal.
@MainActor
@Observable
public final class MirrorHandsModel {
    /// Whether the picture is flipped right now.
    public private(set) var flipped = false
    /// The line under the picture: holding up until the first normal pose, then the instruction while
    /// the picture is flipped, then why the flip dropped.
    public private(set) var message = Words.holdUp
    /// Whether the "Mirror again" button is offered: after the flip has dropped.
    public private(set) var offersAgain = false

    @ObservationIgnored private var mirror = MirrorHands()
    @ObservationIgnored private let feed: CameraFeed
    /// Whether the first normal pose has started the flip. The flip starts once, on that pose.
    @ObservationIgnored private var started = false
    /// The newest position and tracking, for "Mirror again".
    @ObservationIgnored private var latestPosition: Vec2?
    @ObservationIgnored private var tracking: TrackingQuality = .unavailable

    public init(feed: CameraFeed) {
        self.feed = feed
    }

    /// Feeds one camera pose.
    public func receive(_ pose: PoseFrame) {
        tracking = pose.tracking
        guard pose.tracking == .normal else {
            // Before the first normal pose there was no flip to lose, so the line says to hold up instead.
            drop(message: started ? Words.trackingLost : Words.holdUp)
            return
        }
        let position = pose.planPosition
        latestPosition = position
        if !started {
            started = true
            mirror.start(at: position)
            flipped = true
            message = Words.mirrorHandsStill
            return
        }
        let wasFlipped = mirror.flipped
        let stillFlipped = mirror.update(position: position)
        if wasFlipped, !stillFlipped {
            drop(message: Words.mirrorHandsRestored)
        }
    }

    /// Flips the picture again, where the player stands now. Ignored unless tracking is normal.
    public func mirrorAgain() {
        guard tracking == .normal, let latestPosition else { return }
        mirror.start(at: latestPosition)
        flipped = true
        offersAgain = false
        message = Words.mirrorHandsStill
    }

    /// What the stage draws: the camera, flipped while the mirror is on. No rooms.
    public func content(viewportSize: CGSize) -> StageContent {
        var content = StageContent(backdrop: feed.backdrop(viewportSize: viewportSize) ?? .plain)
        content.backdropMirrored = flipped
        content.sceneOpacity = 0
        return content
    }

    private func drop(message text: String) {
        mirror.stop()
        flipped = false
        // Before the first normal pose there was no flip to bring back.
        offersAgain = started
        message = text
    }
}
#endif

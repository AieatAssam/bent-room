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
    /// The line under the picture: what tracking needs until the first normal pose, then the instruction while
    /// the picture is flipped, then why the flip dropped.
    public private(set) var message = Words.tracking(.starting)
    /// Whether the "Mirror again" button is offered: after the flip has dropped.
    public private(set) var offersAgain = false
    /// Set by the app: says each line that changed to VoiceOver, as it happens. A value the view watches could
    /// lose a line, when two poses arrive between two redraws.
    @ObservationIgnored public var onSpeech: ((PlayAnnouncer.Speech) -> Void)?
    @ObservationIgnored private var spokenLines: [String?] = []

    @ObservationIgnored private var mirror = MirrorHands()
    @ObservationIgnored private let feed: CameraFeed
    @ObservationIgnored private let startNewWorld: () -> Void
    /// Whether the first normal pose has started the flip. The flip starts once, on that pose.
    @ObservationIgnored private var started = false
    /// The newest position and tracking, for "Mirror again".
    @ObservationIgnored private var latestPosition: Vec2?
    @ObservationIgnored private var tracking: TrackingQuality = .lost(.unavailable)

    /// `startNewWorld` is the app's reset, which also drops any space kept from the old world.
    public init(feed: CameraFeed, startNewWorld: @escaping () -> Void) {
        self.feed = feed
        self.startNewWorld = startNewWorld
    }

    /// Why the flip last dropped. Decides the words once tracking is back.
    private enum Drop {
        case walked, lostTracking
    }

    @ObservationIgnored private var dropped: Drop?
    /// Whether a new world has been started for the current relocalising. Cleared once tracking is normal again.
    @ObservationIgnored private var startedNewWorld = false

    /// Feeds one camera pose.
    public func receive(_ pose: PoseFrame) {
        defer { updateSpeech() }
        tracking = pose.tracking
        // Nothing here depends on the old world, so a relocalising camera starts a new one, once, and goes on.
        if pose.tracking == .lost(.relocalising), !startedNewWorld {
            startedNewWorld = true
            startNewWorld()
        }
        if let loss = pose.tracking.loss {
            if flipped { drop(.lostTracking) }
            // The old world is given up, so there is no old view to find: the new one is starting.
            message = Words.tracking(loss == .relocalising ? .starting : loss)
            offersAgain = started
            return
        }
        startedNewWorld = false
        let position = pose.planPosition
        latestPosition = position
        if !started {
            started = true
            mirror.start(at: position)
            flipped = true
            message = Words.mirrorHandsStill
            return
        }
        if flipped, !mirror.update(position: position) {
            drop(.walked)
        }
        if !flipped {
            // Tracking is back and the flip is off: say why it stopped, and offer to flip it again.
            message = dropped == .walked ? Words.mirrorHandsRestored : Words.mirrorHandsLostTracking
            offersAgain = true
        }
    }

    /// Flips the picture again, where the player stands now. Ignored unless tracking is normal.
    public func mirrorAgain() {
        guard mirrorAgainEnabled, let latestPosition else { return }
        mirror.start(at: latestPosition)
        flipped = true
        offersAgain = false
        dropped = nil
        message = Words.mirrorHandsStill
        updateSpeech()
    }

    /// Whether tapping "Mirror again" would flip the picture now.
    public var mirrorAgainEnabled: Bool {
        offersAgain && !flipped && tracking == .normal && latestPosition != nil
    }

    /// What the stage draws: the camera, flipped while the mirror is on. No rooms.
    public func content(viewportSize: CGSize) -> StageContent {
        var content = StageContent(backdrop: feed.backdrop(viewportSize: viewportSize) ?? .plain)
        content.backdropMirrored = flipped
        content.sceneOpacity = 0
        return content
    }

    private func updateSpeech() {
        let lines: [String?] = [message]
        for line in LineSpeech.changed(lines, since: spokenLines) {
            onSpeech?(PlayAnnouncer.Speech(text: line, urgent: false))
        }
        spokenLines = lines
    }

    private func drop(_ reason: Drop) {
        mirror.stop()
        flipped = false
        dropped = reason
    }
}
#endif

import BentAR
import BentLevels
import Foundation
import Observation

/// What the player has finished, the two first-time notes, and the guide switch, kept between launches in `UserDefaults`.
/// Unreadable progress is treated as none, so a damaged value never stops the app from opening.
@MainActor
@Observable
public final class ProgressStore {
    /// The keys the values are stored under. Changing one forgets the player's progress.
    static let progressKey = "bentroom.progress"
    static let firstRunKey = "bentroom.firstRunSeen"
    static let peekedKey = "bentroom.hasPeeked"
    static let guideKey = "bentroom.guideOn"

    public private(set) var progress: BentLevels.Progress
    /// Whether the safety note has been shown. It is shown once, before the first game.
    public private(set) var firstRunSeen: Bool
    /// Whether the player has held the screen to see the real room. The hint about it is shown until then.
    public private(set) var hasPeeked: Bool
    /// Whether the guide arrows show. On until the player turns them off.
    public private(set) var guideOn: Bool

    @ObservationIgnored private let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
        progress = ProgressStore.readProgress(defaults)
        firstRunSeen = defaults.bool(forKey: ProgressStore.firstRunKey)
        hasPeeked = defaults.bool(forKey: ProgressStore.peekedKey)
        guideOn = defaults.object(forKey: ProgressStore.guideKey) as? Bool ?? true
    }

    /// Records that `level` is finished, and saves it.
    public func complete(_ level: LevelKind) {
        progress.complete(level)
        if let data = try? JSONEncoder().encode(progress) {
            defaults.set(data, forKey: ProgressStore.progressKey)
        }
    }

    public func markFirstRunSeen() {
        firstRunSeen = true
        defaults.set(true, forKey: ProgressStore.firstRunKey)
    }

    public func markPeeked() {
        hasPeeked = true
        defaults.set(true, forKey: ProgressStore.peekedKey)
    }

    public func setGuideOn(_ on: Bool) {
        guideOn = on
        defaults.set(on, forKey: ProgressStore.guideKey)
    }

    private static func readProgress(_ defaults: UserDefaults) -> BentLevels.Progress {
        guard let data = defaults.data(forKey: progressKey),
              let saved = try? JSONDecoder().decode(BentLevels.Progress.self, from: data) else {
            return BentLevels.Progress()
        }
        return saved
    }
}

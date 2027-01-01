#if canImport(AVFoundation)
import BentAudio
import BentLevels
import Foundation
import XCTest

@MainActor
final class SoundPlayerTests: XCTestCase {
    /// Starting and playing every cue must not crash, and must return at once. Audio work runs
    /// in the background, so a device that stalls cannot hold up the caller. With no device,
    /// play does nothing.
    func testStartPlayEveryCueAndStopDoesNotCrash() {
        let player = SoundPlayer()
        let cues: [SoundCue] = [
            .footstep, .door(crossings: 1), .door(crossings: 2), .pillar,
            .pickUp, .putDown, .refuse, .success,
        ]
        let started = Date()
        player.start()
        for cue in cues {
            player.play(cue)
        }
        player.play(.footstep)
        XCTAssertLessThan(Date().timeIntervalSince(started), 1)
    }
}
#endif

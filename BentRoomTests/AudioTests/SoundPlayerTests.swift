#if canImport(AVFoundation)
import BentAudio
import BentLevels
import XCTest

@MainActor
final class SoundPlayerTests: XCTestCase {
    /// Starting, playing every cue and stopping must not crash, with or without an audio device.
    /// The engine may fail to start on a CI machine; play then does nothing.
    func testStartPlayEveryCueAndStopDoesNotCrash() async {
        let player = SoundPlayer()
        player.start()
        let cues: [SoundCue] = [
            .footstep, .door(crossings: 1), .door(crossings: 2), .pillar,
            .pickUp, .putDown, .refuse, .success,
        ]
        for cue in cues {
            player.play(cue)
        }
        player.stop()
        player.play(.footstep)
    }
}
#endif

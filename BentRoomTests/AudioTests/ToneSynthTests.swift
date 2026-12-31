import BentAudio
import BentLevels
import XCTest

final class ToneSynthTests: XCTestCase {
    private let sampleRate = 44_100.0
    /// Samples at or below this are silent for the purpose of the click checks (about -60 dB).
    private let clickLevel: Float = 0.001
    /// A rendered cue must reach at least this peak, so a silent render fails (about -20 dB).
    private let audibleLevel: Float = 0.1

    private let allCues: [SoundCue] = [
        .footstep, .door(crossings: 1), .door(crossings: 7), .pillar,
        .pickUp, .putDown, .refuse, .success,
    ]

    private func render(_ cue: SoundCue) -> [Float] {
        ToneSynth.samples(for: SoundTable.tone(for: cue), sampleRate: sampleRate)
    }

    func testEveryCueRendersFiniteSamples() {
        for cue in allCues {
            XCTAssertTrue(render(cue).allSatisfy(\.isFinite), "\(cue) has a non-finite sample")
        }
    }

    func testEveryCueIsAudible() {
        for cue in allCues {
            let peak = render(cue).map(abs).max() ?? 0
            XCTAssertGreaterThan(peak, audibleLevel, "\(cue) is silent")
        }
    }

    func testEveryCueStartsAndEndsWithoutAClick() {
        for cue in allCues {
            let samples = render(cue)
            XCTAssertLessThan(abs(samples.first ?? 1), clickLevel, "\(cue) starts with a click")
            XCTAssertLessThan(abs(samples.last ?? 1), clickLevel, "\(cue) ends with a click")
        }
    }

    func testEveryCueDoesNotClip() {
        for cue in allCues {
            let peak = render(cue).map(abs).max() ?? 0
            XCTAssertLessThanOrEqual(peak, 1, "\(cue) clips")
        }
    }

    func testEveryCueLastsAsLongAsTheTableSays() {
        for cue in allCues {
            let duration = SoundTable.tone(for: cue).duration
            let seconds = Double(render(cue).count) / sampleRate
            XCTAssertGreaterThanOrEqual(seconds, duration, "\(cue) is cut short")
            XCTAssertLessThan(seconds - duration, 1 / sampleRate, "\(cue) runs past its duration")
        }
    }

    func testOverlappingNotesAreScaledDownNotClipped() {
        let loud = Tone(
            notes: (0..<5).map { _ in Tone.Note(frequency: 440, start: 0, duration: 0.2) },
            gain: 1,
            timbre: .tone
        )
        let samples = ToneSynth.samples(for: loud, sampleRate: sampleRate)
        let peak = samples.map(abs).max() ?? 0
        XCTAssertLessThanOrEqual(peak, 1)
        XCTAssertGreaterThan(peak, audibleLevel)
    }

    func testEmptyToneRendersNothing() {
        XCTAssertTrue(ToneSynth.samples(for: Tone(notes: [], gain: 1, timbre: .tone), sampleRate: sampleRate).isEmpty)
    }
}

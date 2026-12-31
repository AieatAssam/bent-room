import BentAudio
import BentLevels
import Foundation
import XCTest

final class SoundTableTests: XCTestCase {
    /// Every cue with a fixed tone. The door cue is covered by its own tests.
    private let fixedCues: [SoundCue] = [.footstep, .pillar, .pickUp, .putDown, .refuse, .success]
    /// Middle C, the root of the door scale (Hz).
    private let middleC = 261.63
    /// Pitch classes of C major pentatonic, in semitones above C.
    private let pentatonicSemitones: Set<Int> = [0, 2, 4, 7, 9]

    private func frequency(of crossings: Int) -> Double {
        let notes = SoundTable.tone(for: .door(crossings: crossings)).notes
        XCTAssertEqual(notes.count, 1, "a door crossing sounds one note")
        return notes.first?.frequency ?? 0
    }

    func testEachCrossingChangesPitchFromThePrevious() {
        for crossings in 1..<100 {
            XCTAssertNotEqual(
                frequency(of: crossings),
                frequency(of: crossings + 1),
                "crossings \(crossings) and \(crossings + 1) sound the same pitch"
            )
        }
    }

    func testCrossingsStayInRangeAndOnThePentatonicScale() {
        for crossings in 1...100 {
            let hz = frequency(of: crossings)
            XCTAssertGreaterThanOrEqual(hz, 260, "crossing \(crossings)")
            XCTAssertLessThanOrEqual(hz, 1050, "crossing \(crossings)")
            let semitones = 12 * log2(hz / middleC)
            let nearest = semitones.rounded()
            XCTAssertLessThan(abs(semitones - nearest), 0.05, "crossing \(crossings) is off the semitone grid")
            let pitchClass = ((Int(nearest) % 12) + 12) % 12
            XCTAssertTrue(
                pentatonicSemitones.contains(pitchClass),
                "crossing \(crossings) is not on C major pentatonic"
            )
        }
    }

    func testFirstTwoOctavesGoUpThenComeBackDown() {
        let climb = (1...11).map(frequency(of:))
        XCTAssertEqual(climb, climb.sorted(), "the first 11 crossings climb")
        XCTAssertEqual(climb.last ?? 0, 1046.50, accuracy: 0.01, "the climb ends two octaves up")
        let descent = (11...21).map(frequency(of:))
        XCTAssertEqual(descent, descent.sorted(by: >), "crossings 11 to 21 fall back")
    }

    func testPillarIsTheLowestTonalCue() {
        let pillarLow = lowestFrequency(of: .pillar)
        for cue in fixedCues where cue != .pillar && cue != .footstep {
            XCTAssertGreaterThan(lowestFrequency(of: cue), pillarLow, "\(cue) is not above the pillar note")
        }
        XCTAssertEqual(pillarLow, 110, accuracy: 0.01)
    }

    func testFootstepIsShortAndQuiet() {
        let tone = SoundTable.tone(for: .footstep)
        XCTAssertLessThan(tone.duration, 0.12)
        XCTAssertLessThanOrEqual(tone.gain, 0.3)
        XCTAssertEqual(tone.timbre, .tap)
    }

    func testPickUpRisesAndPutDownFalls() {
        let pickUp = SoundTable.tone(for: .pickUp).notes.map(\.frequency)
        XCTAssertEqual(pickUp.count, 2)
        XCTAssertLessThan(pickUp[0], pickUp[1])
        let putDown = SoundTable.tone(for: .putDown).notes.map(\.frequency)
        XCTAssertEqual(putDown.count, 2)
        XCTAssertGreaterThan(putDown[0], putDown[1])
    }

    func testRefuseIsTwoEqualLowNotes() {
        let refuse = SoundTable.tone(for: .refuse).notes
        XCTAssertEqual(refuse.count, 2)
        XCTAssertEqual(refuse[0].frequency, refuse[1].frequency)
        XCTAssertLessThan(refuse[0].frequency, 200)
    }

    func testSuccessIsAnArpeggioUnderOneAndAHalfSeconds() {
        let success = SoundTable.tone(for: .success)
        let pitches = success.notes.map(\.frequency)
        XCTAssertGreaterThanOrEqual(pitches.count, 3)
        XCTAssertEqual(pitches, pitches.sorted(), "the arpeggio rises")
        XCTAssertLessThan(success.duration, 1.2)
    }

    private func lowestFrequency(of cue: SoundCue) -> Double {
        SoundTable.tone(for: cue).notes.map(\.frequency).min() ?? .infinity
    }
}

import BentAudio
import XCTest

final class VoiceMixerTests: XCTestCase {
    /// Renders `frames` frames into a buffer that starts full of junk, so every frame must be written.
    private func render(_ mixer: VoiceMixer, frames: Int) -> [Float] {
        var output = [Float](repeating: 9, count: frames)
        output.withUnsafeMutableBufferPointer { buffer in
            mixer.render(into: buffer.baseAddress!, frameCount: frames)
        }
        return output
    }

    private func assertSamples(_ actual: [Float], _ expected: [Float], file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(actual.count, expected.count, file: file, line: line)
        for (a, e) in zip(actual, expected) {
            XCTAssertEqual(a, e, accuracy: 1e-5, file: file, line: line)
        }
    }

    func testSilentWhenNothingIsScheduled() {
        assertSamples(render(VoiceMixer(), frames: 4), [0, 0, 0, 0])
    }

    func testPlaysAScheduledSoundAsItIs() {
        let mixer = VoiceMixer()
        mixer.schedule([0.1, -0.2, 0.3])
        assertSamples(render(mixer, frames: 3), [0.1, -0.2, 0.3])
    }

    func testSumsTwoSounds() {
        let mixer = VoiceMixer()
        mixer.schedule([0.25, 0.5])
        mixer.schedule([0.25, 0])
        assertSamples(render(mixer, frames: 2), [0.5, 0.5])
    }

    func testGoesSilentAtTheEndOfTheSound() {
        let mixer = VoiceMixer()
        mixer.schedule([0.5, 0.5])
        assertSamples(render(mixer, frames: 4), [0.5, 0.5, 0, 0])
        assertSamples(render(mixer, frames: 2), [0, 0])
    }

    func testCutsTheOldestSoundWhenAllVoicesAreBusy() {
        let mixer = VoiceMixer()
        for index in 0..<VoiceMixer.voiceCount {
            mixer.schedule([Float](repeating: 0.01 * Float(index + 1), count: 10))
        }
        // The oldest sound (0.01) is cut, so the sum is 0.02 + 0.03 + 0.04 + 0.05 + 0.06 + 0.5.
        mixer.schedule([0.5])
        assertSamples(render(mixer, frames: 1), [0.7])
    }

    func testClampsTheSumToUnitRange() {
        let loud = VoiceMixer()
        loud.schedule([0.8])
        loud.schedule([0.8])
        assertSamples(render(loud, frames: 1), [1])

        let quiet = VoiceMixer()
        quiet.schedule([-0.8])
        quiet.schedule([-0.8])
        assertSamples(render(quiet, frames: 1), [-1])
    }
}

import Foundation

/// Sums short mono sounds into one output buffer. It has no audio device in it, so it runs
/// and is tested anywhere.
///
/// `schedule` is called on the main actor and `render` on the audio thread. They share one lock,
/// held only while copying or summing. `render` allocates nothing.
public final class VoiceMixer: @unchecked Sendable {
    /// Sounds that can overlap. A new sound takes the next voice in turn and cuts short whatever
    /// that voice was playing. Our choice: six is enough for a footstep, a door tone and a pillar
    /// note together, with room to spare.
    public static let voiceCount = 6

    private struct Voice {
        var samples: [Float] = []
        var position = 0
    }

    private let lock = NSLock()
    private var voices = [Voice](repeating: Voice(), count: VoiceMixer.voiceCount)
    private var nextVoice = 0

    public init() {}

    /// Plays `samples` from the start on the next voice in turn.
    public func schedule(_ samples: [Float]) {
        lock.lock()
        defer { lock.unlock() }
        voices[nextVoice] = Voice(samples: samples)
        nextVoice = (nextVoice + 1) % Self.voiceCount
    }

    /// Writes `frameCount` mono frames to `output`: the sum of every playing voice, clamped to
    /// -1...1. Writes silence when no voice is playing.
    public func render(into output: UnsafeMutablePointer<Float>, frameCount: Int) {
        guard frameCount > 0 else { return }
        lock.lock()
        defer { lock.unlock() }
        for frame in 0..<frameCount {
            output[frame] = 0
        }
        for index in voices.indices {
            let samples = voices[index].samples
            var position = voices[index].position
            var frame = 0
            while frame < frameCount, position < samples.count {
                output[frame] += samples[position]
                frame += 1
                position += 1
            }
            voices[index].position = position
        }
        for frame in 0..<frameCount {
            output[frame] = min(max(output[frame], -1), 1)
        }
    }
}

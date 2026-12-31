import Foundation

/// Renders a `Tone` to PCM samples. Pure Swift, so it is tested on any platform.
public enum ToneSynth {
    /// Fade in at the start of each note, in seconds. Long enough to stop a click, short
    /// enough that the attack still feels immediate.
    private static let attack = 0.004
    /// Fade out at the end of each note, in seconds. A raised-cosine fade reaches zero
    /// smoothly, so no note stops with a click.
    private static let release = 0.01
    /// How fast a `tone` note decays, as a fraction of its length. It is at about 14% of
    /// its start level when the note ends, then the release fade takes it to zero.
    private static let toneDecayFraction = 0.5
    /// How fast a `tap` note decays, as a fraction of its length. It is almost silent
    /// by the end.
    private static let tapDecayFraction = 0.2

    /// The samples for `tone` at `sampleRate` (Hz). The result runs for the tone's duration,
    /// rounded up to a whole sample. Overlapping notes are summed, and the whole tone is scaled
    /// down only if its sum would go past 1.
    public static func samples(for tone: Tone, sampleRate: Double) -> [Float] {
        guard sampleRate > 0, tone.duration > 0 else { return [] }
        let count = Int((tone.duration * sampleRate).rounded(.up))
        var mix = [Double](repeating: 0, count: count)
        for note in tone.notes {
            guard note.duration > 0 else { continue }
            let first = max(0, Int((note.start * sampleRate).rounded(.up)))
            let end = min(count, Int(((note.start + note.duration) * sampleRate).rounded(.up)))
            guard first < end else { continue }
            for index in first..<end {
                let time = Double(index) / sampleRate - note.start
                let envelope = envelope(at: time, duration: note.duration, timbre: tone.timbre)
                mix[index] += tone.gain * envelope * sin(2 * Double.pi * note.frequency * time)
            }
        }
        let peak = mix.reduce(0) { max($0, abs($1)) }
        let scale = peak > 1 ? 1 / peak : 1
        return mix.map { Float($0 * scale) }
    }

    /// The level of one note at `time` seconds after its start, from 0 to 1.
    private static func envelope(at time: Double, duration: Double, timbre: Tone.Timbre) -> Double {
        let fadeIn = min(attack, duration / 2)
        let fadeOut = min(release, duration / 2)
        let rise = time < fadeIn ? raisedCosine(time / fadeIn) : 1
        let remaining = duration - time
        let fall = remaining < fadeOut ? raisedCosine(remaining / fadeOut) : 1
        let decayFraction = timbre == .tap ? tapDecayFraction : toneDecayFraction
        let decay = exp(-time / (duration * decayFraction))
        return rise * fall * decay
    }

    /// Rises smoothly from 0 at `x` = 0 to 1 at `x` = 1.
    private static func raisedCosine(_ x: Double) -> Double {
        0.5 - 0.5 * cos(Double.pi * x)
    }
}

import BentLevels

/// A short synthesised sound: sine notes that may overlap, with one peak gain and one timbre.
public struct Tone: Hashable, Sendable {
    /// One sine note on the tone's timeline.
    public struct Note: Hashable, Sendable {
        /// Pitch in hertz.
        public var frequency: Double
        /// When the note starts, in seconds from the start of the tone.
        public var start: Double
        /// How long the note sounds, in seconds.
        public var duration: Double

        public init(frequency: Double, start: Double, duration: Double) {
            self.frequency = frequency
            self.start = start
            self.duration = duration
        }
    }

    /// `tone` decays slowly, like a bell or a chime. `tap` drops away fast, like a knock.
    public enum Timbre: Hashable, Sendable {
        case tone, tap
    }

    public var notes: [Note]
    /// Peak amplitude of each note, from 0 to 1.
    public var gain: Double
    public var timbre: Timbre

    public init(notes: [Note], gain: Double, timbre: Timbre) {
        self.notes = notes
        self.gain = gain
        self.timbre = timbre
    }

    /// Length in seconds, from the start of the first note to the end of the last.
    public var duration: Double {
        notes.map { $0.start + $0.duration }.max() ?? 0
    }
}

/// The sound each cue plays. Every cue maps to a tone, so a cue never needs an asset file.
public enum SoundTable {
    /// The door tone climbs C major pentatonic from middle C to the C above that, two octaves
    /// in all, and then falls back (Hz). Its range is kept clear of the thud and the pillar note.
    private static let doorScale: [Double] = [
        261.63, 293.66, 329.63, 392.00, 440.00, 523.25,
        587.33, 659.26, 783.99, 880.00, 1046.50,
    ]
    /// Steps in one up-and-back cycle of the door scale. The top and bottom notes each
    /// appear once per cycle, so no end note repeats twice in a row.
    private static let doorCycle = 2 * (doorScale.count - 1)

    /// Length of one door note in seconds. Long enough to hear the pitch, short enough not to
    /// hold up the next step.
    private static let doorNoteDuration = 0.25
    private static let doorGain = 0.3

    /// Footstep thud, in hertz. Low and soft so it sits under the other sounds.
    private static let footstepFrequency = 80.0
    /// Phone speakers hardly sound anything below about 200 Hz, so the two low cues carry these
    /// multiples of their pitch too. The ear still hears the low note.
    private static let lowCueHarmonics = [1.0, 2.0, 3.0]
    private static let footstepDuration = 0.1
    private static let footstepGain = 0.12

    /// The pillar note, in hertz: the lowest tonal sound in the game.
    private static let pillarFrequency = 110.0
    private static let pillarDuration = 0.8
    private static let pillarGain = 0.15

    /// Refuse: two equal dull notes, a tap timbre on a low pitch (Hz).
    private static let refuseFrequency = 146.83
    private static let refuseSpacing = 0.15
    private static let refuseDuration = 0.1
    private static let refuseGain = 0.35

    /// Pick up and put down: two notes, each `pairSpacing` seconds after the last.
    private static let pairSpacing = 0.08
    private static let pairNoteDuration = 0.1
    private static let pairGain = 0.3

    /// Success: a rising arpeggio, C major from C5 up to C6 (Hz), under 1.2 seconds.
    private static let arpeggioFrequencies = [523.25, 659.26, 783.99, 1046.50]
    private static let arpeggioSpacing = 0.1
    private static let arpeggioNoteDuration = 0.25
    private static let arpeggioGain = 0.25

    public static func tone(for cue: SoundCue) -> Tone {
        switch cue {
        case .footstep:
            return Tone(
                notes: lowNote(footstepFrequency, duration: footstepDuration),
                gain: footstepGain,
                timbre: .tap
            )
        case .door(let crossings):
            return doorTone(crossings: crossings)
        case .pillar:
            return Tone(
                notes: lowNote(pillarFrequency, duration: pillarDuration),
                gain: pillarGain,
                timbre: .tone
            )
        case .pickUp:
            return pair(from: 523.25, to: 659.26)
        case .putDown:
            return pair(from: 523.25, to: 392.00)
        case .refuse:
            return Tone(
                notes: [
                    .init(frequency: refuseFrequency, start: 0, duration: refuseDuration),
                    .init(frequency: refuseFrequency, start: refuseSpacing, duration: refuseDuration),
                ],
                gain: refuseGain,
                timbre: .tap
            )
        case .success:
            return Tone(
                notes: arpeggioFrequencies.enumerated().map { index, frequency in
                    .init(
                        frequency: frequency,
                        start: Double(index) * arpeggioSpacing,
                        duration: arpeggioNoteDuration
                    )
                },
                gain: arpeggioGain,
                timbre: .tone
            )
        }
    }

    /// The door tone for one crossing. It walks the scale up and back down, one step per
    /// crossing, so each crossing sounds a different pitch from the one before it.
    private static func doorTone(crossings: Int) -> Tone {
        let step = (max(crossings, 1) - 1) % doorCycle
        let index = step < doorScale.count ? step : doorCycle - step
        return Tone(
            notes: [.init(frequency: doorScale[index], start: 0, duration: doorNoteDuration)],
            gain: doorGain,
            timbre: .tone
        )
    }

    private static func lowNote(_ frequency: Double, duration: Double) -> [Tone.Note] {
        lowCueHarmonics.map { .init(frequency: frequency * $0, start: 0, duration: duration) }
    }

    private static func pair(from first: Double, to second: Double) -> Tone {
        Tone(
            notes: [
                .init(frequency: first, start: 0, duration: pairNoteDuration),
                .init(frequency: second, start: pairSpacing, duration: pairNoteDuration),
            ],
            gain: pairGain,
            timbre: .tone
        )
    }
}

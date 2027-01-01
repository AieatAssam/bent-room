#if canImport(AVFoundation)
import AVFoundation
import BentLevels

/// Plays the game's sounds. They are all synthesised; there are no asset files.
///
/// Every sound is mixed by one source node, so a door tone and a footstep can start together.
/// The engine is touched only on a private queue, never on the main actor. A stalled audio
/// device therefore delays sound, and never the game. A sound that cannot play is skipped.
@MainActor
public final class SoundPlayer {
    private let host = AudioHost()

    public init() {}

    /// Starts the audio engine in the background. Play carries on silently if it cannot start.
    public func start() {
        host.start()
    }

    /// Plays the sound for `cue`. Returns at once; the sound starts on the audio queue.
    public func play(_ cue: SoundCue) {
        host.play(cue)
    }
}

/// Owns the engine and the mixer. Every method runs on `queue`, so a device that blocks the
/// engine blocks only that queue.
private final class AudioHost: @unchecked Sendable {
    /// Rate of the rendered buffers, in hertz. The engine's mixer converts it to the device rate.
    private static let sampleRate = 44_100.0
    /// How long to wait after a failed start before trying again. Our choice: a stalled device
    /// is not polled on every cue, and a short route change is still recovered quickly.
    private static let retryInterval: DispatchTimeInterval = .seconds(5)
    /// A cue still queued after this long has missed its beat, so it is dropped rather than played
    /// late. Our choice: a fifth of a second is well past any normal queue delay.
    private static let maxCueAgeNanoseconds: UInt64 = 200_000_000

    private let queue = DispatchQueue(label: "BentRoom.audio")
    private var engine: AVAudioEngine?
    private var mixer: VoiceMixer?
    private var samplesByTone: [Tone: [Float]] = [:]
    /// True once `start()` has been called. A route change or phone call can stop the engine
    /// on its own, and `play` restarts it while this is true.
    private var wantsRunning = false
    private var nextStartAttempt = DispatchTime.now()

    func start() {
        queue.async {
            self.wantsRunning = true
            self.startIfDue()
        }
    }

    func play(_ cue: SoundCue) {
        let requested = DispatchTime.now()
        queue.async {
            self.playOnQueue(cue, requested: requested)
        }
    }

    private var isRunning: Bool {
        engine?.isRunning ?? false
    }

    private func playOnQueue(_ cue: SoundCue, requested: DispatchTime) {
        guard DispatchTime.now().uptimeNanoseconds - requested.uptimeNanoseconds <= Self.maxCueAgeNanoseconds else {
            return
        }
        if !isRunning {
            guard wantsRunning else { return }
            startIfDue()
        }
        guard isRunning, let mixer else { return }
        let samples = samples(for: SoundTable.tone(for: cue))
        guard !samples.isEmpty else { return }
        mixer.schedule(samples)
    }

    /// Tries once to bring the engine up, unless the last try failed less than `retryInterval` ago.
    private func startIfDue() {
        if isRunning { return }
        guard DispatchTime.now() >= nextStartAttempt else { return }
        #if os(iOS)
        // `.ambient` with `.mixWithOthers` lets the mute switch silence the game and keeps
        // other audio playing.
        try? AVAudioSession.sharedInstance().setCategory(
            .ambient, mode: .default, options: [.mixWithOthers]
        )
        #endif
        guard let engine = engine ?? buildEngine() else {
            nextStartAttempt = DispatchTime.now() + Self.retryInterval
            return
        }
        self.engine = engine
        engine.prepare()
        do {
            try engine.start()
        } catch {
            nextStartAttempt = DispatchTime.now() + Self.retryInterval
        }
    }

    /// Builds the engine and its one source node once. Returns nil if the format cannot be made.
    private func buildEngine() -> AVAudioEngine? {
        guard let format = AVAudioFormat(standardFormatWithSampleRate: Self.sampleRate, channels: 1) else {
            return nil
        }
        let mixer = VoiceMixer()
        let source = AVAudioSourceNode(format: format) { _, _, frameCount, audioBufferList in
            let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)
            guard let data = buffers.first?.mData else { return noErr }
            mixer.render(into: data.assumingMemoryBound(to: Float.self), frameCount: Int(frameCount))
            return noErr
        }
        let engine = AVAudioEngine()
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: format)
        self.mixer = mixer
        return engine
    }

    /// The rendered samples for `tone`, rendered once and then reused.
    private func samples(for tone: Tone) -> [Float] {
        if let cached = samplesByTone[tone] {
            return cached
        }
        let samples = ToneSynth.samples(for: tone, sampleRate: Self.sampleRate)
        samplesByTone[tone] = samples
        return samples
    }
}
#endif

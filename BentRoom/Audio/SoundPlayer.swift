#if canImport(AVFoundation)
import AVFoundation
import BentLevels

/// Plays the game's sounds. They are all synthesised; there are no asset files.
///
/// Sounds play on a fixed pool of player nodes, so a door tone and a footstep can start
/// together. A sound that cannot play is skipped, so audio never stops the game.
@MainActor
public final class SoundPlayer {
    /// Rate of the rendered buffers, in hertz. The engine's mixer converts it to the device rate.
    private static let sampleRate = 44_100.0
    /// Player nodes in the pool. Each sound takes the next node in turn, so up to this many
    /// sounds overlap. A new sound on a busy node cuts the old one short.
    private static let voiceCount = 6

    private let engine = AVAudioEngine()
    private var voices: [AVAudioPlayerNode] = []
    private var nextVoice = 0
    private var format: AVAudioFormat?
    private var buffers: [Tone: AVAudioPCMBuffer] = [:]
    /// True from `start()` until `stop()`. A route change or phone call can stop the engine
    /// on its own, and `play` restarts it while this is true.
    private var wantsRunning = false

    public init() {}

    /// Starts the audio engine. Play carries on silently if it cannot start.
    public func start() {
        wantsRunning = true
        startEngine()
    }

    /// Stops the audio engine.
    public func stop() {
        wantsRunning = false
        engine.stop()
    }

    /// Plays the sound for `cue` on the next free node. Does nothing if audio is not running.
    public func play(_ cue: SoundCue) {
        if !engine.isRunning {
            guard wantsRunning else { return }
            startEngine()
            guard engine.isRunning else { return }
        }
        let tone = SoundTable.tone(for: cue)
        guard let buffer = buffer(for: tone), !voices.isEmpty else { return }
        let voice = voices[nextVoice]
        nextVoice = (nextVoice + 1) % voices.count
        // A node must be playing before a buffer is scheduled on it.
        if !voice.isPlaying {
            voice.play()
        }
        voice.scheduleBuffer(buffer, at: nil, options: .interrupts, completionHandler: nil)
    }

    /// Tries once to bring the engine up. It is safe to call when the engine is already running.
    private func startEngine() {
        #if os(iOS)
        // `.ambient` with `.mixWithOthers` lets the mute switch silence the game and keeps
        // other audio playing.
        try? AVAudioSession.sharedInstance().setCategory(
            .ambient, mode: .default, options: [.mixWithOthers]
        )
        #endif
        guard prepareGraph() else { return }
        engine.prepare()
        // A failed start leaves the engine stopped, and `play` skips the sound.
        try? engine.start()
        guard engine.isRunning else { return }
        for voice in voices where !voice.isPlaying {
            voice.play()
        }
    }

    /// Builds the node graph once. Returns false if the audio format cannot be made.
    private func prepareGraph() -> Bool {
        if !voices.isEmpty { return true }
        guard let format = AVAudioFormat(standardFormatWithSampleRate: Self.sampleRate, channels: 1) else {
            return false
        }
        self.format = format
        for _ in 0..<Self.voiceCount {
            let voice = AVAudioPlayerNode()
            engine.attach(voice)
            engine.connect(voice, to: engine.mainMixerNode, format: format)
            voices.append(voice)
        }
        return true
    }

    /// The rendered buffer for `tone`, rendered once and then reused.
    private func buffer(for tone: Tone) -> AVAudioPCMBuffer? {
        if let cached = buffers[tone] {
            return cached
        }
        let samples = ToneSynth.samples(for: tone, sampleRate: Self.sampleRate)
        guard let format,
              !samples.isEmpty,
              let buffer = AVAudioPCMBuffer(
                  pcmFormat: format,
                  frameCapacity: AVAudioFrameCount(samples.count)
              ),
              let channel = buffer.floatChannelData?[0]
        else {
            return nil
        }
        for (index, sample) in samples.enumerated() {
            channel[index] = sample
        }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        buffers[tone] = buffer
        return buffer
    }
}
#endif

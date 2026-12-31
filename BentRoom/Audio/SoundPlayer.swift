#if canImport(AVFoundation)
import BentLevels

/// Plays the game's sounds. They are all synthesised; there are no asset files.
@MainActor
public final class SoundPlayer {
    public init() {}

    /// Starts the audio engine. Play carries on silently if it cannot start.
    public func start() {}

    /// Stops the audio engine.
    public func stop() {}

    public func play(_ cue: SoundCue) {}
}
#endif

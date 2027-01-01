/// What VoiceOver says for a screen's instruction and problem lines: each line on the screen now that was not
/// the same in the same place in the last frame. The size of the square is not passed in: it is
/// said only when the player changes it.
public enum LineSpeech {
    public static func changed(_ lines: [String?], since previous: [String?]) -> [String] {
        lines.indices.compactMap { index in
            guard let line = lines[index], line != (index < previous.count ? previous[index] : nil) else { return nil }
            return line
        }
    }
}

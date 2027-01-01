/// What VoiceOver says as the words over the play screen change. Only a change is said, a notice comes before
/// the other words in the same frame and is said urgently, and the same text is not said twice in a row:
/// it may be said again only after it has left the screen.
public struct PlayAnnouncer: Equatable {
    public struct Speech: Equatable {
        public let text: String
        /// True for a notice, which is said at high priority so it cuts in over other speech.
        public let urgent: Bool

        public init(text: String, urgent: Bool) {
            self.text = text
            self.urgent = urgent
        }
    }

    /// The words seen in the previous frame, so that only a change is said.
    private var previous = OnScreen()
    /// The last text said, while it is still on the screen.
    private var lastSaid: String?

    public init() {}

    /// The speech for this frame's words. Each argument is the text on screen, or nil when nothing shows.
    public mutating func speech(notice: String?, objective: String?, message: String?, passing: String?) -> [Speech] {
        let now = OnScreen(notice: notice, objective: objective, message: message, passing: passing)
        let changes: [(text: String?, before: String?, urgent: Bool)] = [
            (now.notice, previous.notice, true),
            (now.objective, previous.objective, false),
            (now.message, previous.message, false),
            (now.passing, previous.passing, false),
        ]
        var out: [Speech] = []
        for change in changes {
            guard let text = change.text, text != change.before, text != lastSaid else { continue }
            out.append(Speech(text: text, urgent: change.urgent))
            lastSaid = text
        }
        // Once the last text said has left the screen, the same text may be said again when it returns.
        let onScreen = [now.notice, now.objective, now.message, now.passing].compactMap { $0 }
        if let lastSaid, !onScreen.contains(lastSaid) {
            self.lastSaid = nil
        }
        previous = now
        return out
    }

    /// The four lines on the screen in one frame.
    private struct OnScreen: Equatable {
        var notice: String?
        var objective: String?
        var message: String?
        var passing: String?
    }
}

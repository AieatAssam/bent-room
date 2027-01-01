#if os(iOS)
import SwiftUI

/// Says `text` to VoiceOver. An urgent line cuts in over other speech.
func announce(_ text: String, urgent: Bool = false) {
    var spoken = AttributedString(text)
    if urgent {
        spoken.accessibilitySpeechAnnouncementPriority = .high
    }
    AccessibilityNotification.Announcement(spoken).post()
}
#endif

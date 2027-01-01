#if os(iOS)
import SwiftUI
#endif

/// Says a line to VoiceOver. An urgent line cuts in over other speech. Silent on a Mac, where only tests run.
func announce(_ speech: PlayAnnouncer.Speech) {
    #if os(iOS)
    var spoken = AttributedString(speech.text)
    if speech.urgent {
        spoken.accessibilitySpeechAnnouncementPriority = .high
    }
    AccessibilityNotification.Announcement(spoken).post()
    #endif
}

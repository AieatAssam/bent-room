import BentUI
import SwiftUI

@main
struct BentRoomApp: App {
    @State private var app = BentRoomApp.makeApp()

    var body: some Scene {
        WindowGroup {
            BentRoomRoot(app: app)
                .onAppear { app.start() }
        }
    }

    /// `-scriptedWalk loop|flip|bent` plays that level from a scripted walk. Otherwise the phone's camera runs.
    private static func makeApp() -> AppModel {
        #if DEBUG
        // `-screen <case>` opens one screen of the gallery, reached by the app's own routes (Tools/screens.sh).
        if let screen = ScreenGallery.screen(arguments: ProcessInfo.processInfo.arguments) {
            return screen.makeApp()
        }
        #endif
        let progress = ProgressStore(defaults: .standard)
        if let level = ScriptedWalk.level(arguments: ProcessInfo.processInfo.arguments) {
            return AppModel.scripted(level: level, progress: progress)
        }
        return AppModel(feed: LiveFeed(), progress: progress)
    }
}

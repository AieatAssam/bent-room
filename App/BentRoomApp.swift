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
        if let level = ScriptedWalk.level(arguments: ProcessInfo.processInfo.arguments) {
            return AppModel.scripted(level: level)
        }
        return AppModel(feed: LiveFeed())
    }
}

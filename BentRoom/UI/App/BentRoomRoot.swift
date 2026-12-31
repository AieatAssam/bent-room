#if os(iOS)
import SwiftUI

/// Shows the screen the app model's route names. Nothing else decides what is on screen.
public struct BentRoomRoot: View {
    private let app: AppModel

    public init(app: AppModel) {
        self.app = app
    }

    public var body: some View {
        switch app.route {
        case .play(let model)?:
            PlayScreen(app: app, model: model)
        case .cameraProblem(let problem)?:
            Text(String(describing: problem))
                .padding()
        case nil:
            Color.clear
        }
    }
}
#endif

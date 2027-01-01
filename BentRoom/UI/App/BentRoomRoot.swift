#if os(iOS)
import BentAR
import BentLevels
import SwiftUI

/// Shows the screen the app model's route names. Nothing else decides what is on screen. Screens fade
/// in and out, and do not animate at all when Reduce Motion is on.
public struct BentRoomRoot: View {
    private let app: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(app: AppModel) {
        self.app = app
    }

    public var body: some View {
        ZStack {
            Paper.ground.ignoresSafeArea()
            screen
                .transition(.opacity)
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: Paper.screenFade), value: screenName)
        .preferredColorScheme(.light)
        .statusBarHidden(app.isOnCameraScreen)
    }

    @ViewBuilder
    private var screen: some View {
        switch app.route {
        case .firstRun?:
            FirstRunView(app: app)
        case .tour(let model)?:
            TourView(model: model)
        case .levels?:
            LevelListView(app: app)
        case .setup(let model)?:
            SetupView(app: app, model: model)
        case .play(let model)?:
            PlayScreen(app: app, model: model)
        case .mirrorHands(let model)?:
            MirrorHandsView(app: app, model: model)
        case .cameraProblem(let problem)?:
            CameraProblemView(app: app, problem: problem)
        case nil:
            Color.clear
        }
    }

    /// Which screen is shown, as a name, so that the fade runs only when the screen changes.
    private var screenName: String {
        switch app.route {
        case .firstRun?: "firstRun"
        case .tour?: "tour"
        case .levels?: "levels"
        case .setup?: "setup"
        case .play?: "play"
        case .mirrorHands?: "mirrorHands"
        case .cameraProblem?: "cameraProblem"
        case nil: "none"
        }
    }
}
#endif

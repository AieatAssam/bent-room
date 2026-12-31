#if os(iOS)
import SwiftUI

/// The play screen: the stage full screen, with the words over it.
public struct PlayScreen: View {
    private let app: AppModel
    private let model: PlayModel

    public init(app: AppModel, model: PlayModel) {
        self.app = app
        self.model = model
    }

    public var body: some View {
        ZStack {
            if let stage = app.stage {
                StageView(renderer: stage,
                          content: { model.content(viewportSize: $0) },
                          onError: { _ in })
                    .ignoresSafeArea()
            }
            VStack {
                Text(model.hud?.objective ?? "")
                Spacer()
                Text(model.hud?.notice ?? model.hud?.message ?? "")
            }
            .padding()
        }
    }
}
#endif

#if os(iOS)
import SwiftUI

/// Mirror Hands: the live camera, flipped, with one line and the way back.
struct MirrorHandsView: View {
    let app: AppModel
    let model: MirrorHandsModel

    var body: some View {
        ZStack {
            StageLayer(app: app) { model.content(viewportSize: $0) }
            VStack(spacing: Paper.paragraphGap) {
                HStack {
                    LeaveButton(action: app.showLevels)
                    Spacer()
                }
                Spacer()
                PaperNote {
                    Text(model.message)
                        .font(.title3.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .paperColumn()
                if model.offersAgain {
                    PaperButton(title: Words.mirrorAgain, prominent: true) {
                        model.mirrorAgain()
                    }
                    .disabled(!model.mirrorAgainEnabled)
                    .paperColumn()
                }
            }
            .padding(Paper.margin)
            .dynamicTypeSize(...Paper.largestTypeOverCamera)
        }
    }
}
#endif

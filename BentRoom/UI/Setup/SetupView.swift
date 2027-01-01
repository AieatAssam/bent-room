#if os(iOS)
import BentLevels
import SwiftUI

/// The setup screen, on the live camera: one instruction at a time, with the grid on the floor once it
/// is walked, and one main button.
struct SetupView: View {
    let app: AppModel
    let model: SetupModel

    var body: some View {
        ZStack {
            StageLayer(app: app) { model.content(viewportSize: $0) }
            VStack(alignment: .leading, spacing: Paper.paragraphGap) {
                LeaveButton(action: app.showLevels)
                // The notes scroll only when large type makes them taller than the space above the buttons.
                // At normal sizes they are plain, so a touch on the camera beneath still reaches it.
                ViewThatFits(in: .vertical) {
                    notes
                    ScrollView {
                        notes
                    }
                }
                Spacer()
                ForEach(Array(model.screen.buttons.enumerated()), id: \.offset) { index, button in
                    PaperButton(title: button.title, prominent: index == 0) {
                        model.perform(button.action)
                    }
                    .disabled(!button.enabled)
                    .paperColumn()
                }
            }
            .padding(Paper.margin)
            .dynamicTypeSize(...Paper.largestTypeOverCamera)
        }
    }

    private var notes: some View {
        VStack(alignment: .leading, spacing: Paper.paragraphGap) {
            if let problem = model.screen.problem {
                PaperNote {
                    Text(problem)
                        .font(.headline)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if let instruction = model.screen.instruction {
                PaperNote {
                    Text(instruction)
                        .font(.title3.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    if let detail = model.screen.detail {
                        Text(detail)
                            .font(.largeTitle.weight(.heavy))
                    }
                }
            }
        }
        .paperColumn(alignment: .leading)
    }
}
#endif

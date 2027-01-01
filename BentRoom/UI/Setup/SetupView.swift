#if os(iOS)
import BentLevels
import SwiftUI

/// The setup screen, on the live camera: one instruction at a time, with the level's square on the ground,
/// and one main button.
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
                if let size = model.screen.size {
                    sizeRow(size)
                        .paperColumn()
                }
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

    /// The size of the square between the two buttons that change it. The row stays one line at any type size,
    /// so that the picture of the ground above it stays large.
    private func sizeRow(_ size: SetupModel.Screen.Size) -> some View {
        HStack(spacing: Paper.paragraphGap) {
            PaperButton(title: Words.smaller, prominent: false) {
                model.perform(.smaller)
            }
            .disabled(!size.canShrink)
            .accessibilityLabel(Words.smallerSquare)
            PaperLabel(text: size.side)
            PaperButton(title: Words.larger, prominent: false) {
                model.perform(.larger)
            }
            .disabled(!size.canGrow)
            .accessibilityLabel(Words.largerSquare)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.5)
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
                }
            }
        }
        .paperColumn(alignment: .leading)
    }
}
#endif

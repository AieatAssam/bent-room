#if os(iOS)
import CoreGraphics
import SwiftUI

/// The full-screen stage behind a camera screen. Until the stage exists, the paper ground shows.
struct StageLayer: View {
    let app: AppModel
    let content: @MainActor (CGSize) -> StageContent

    var body: some View {
        if let stage = app.stage {
            StageView(renderer: stage, content: content, onError: { app.stageFailed($0) })
                .ignoresSafeArea()
        } else {
            Paper.ground.ignoresSafeArea()
        }
    }
}

/// The X in the top left corner of a camera screen: back to the level list.
struct LeaveButton: View {
    let app: AppModel
    /// Runs the leave through the play screen's peek guard. Elsewhere it runs at once.
    var press: (() -> Void) -> Void = { $0() }

    var body: some View {
        Button {
            press { app.showLevels() }
        } label: {
            PaperDisc {
                Image(systemName: "xmark")
                    .font(.headline.weight(.heavy))
                    .foregroundStyle(Paper.ink)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Words.leave)
    }
}

/// An arrow on the paper, turned to point `angle` radians clockwise from straight ahead.
struct WayArrow: View {
    let angle: Double
    let label: String

    var body: some View {
        PaperDisc {
            Image(systemName: "arrow.up")
                .font(.system(size: 26, weight: .heavy))
                .foregroundStyle(Paper.ink)
                .rotationEffect(.radians(angle))
        }
        .accessibilityLabel(label)
    }
}
#endif

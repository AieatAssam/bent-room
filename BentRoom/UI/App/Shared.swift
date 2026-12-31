#if os(iOS)
import CoreGraphics
import SwiftUI

/// The full-screen stage behind a camera screen. Until the stage exists, the paper ground shows.
struct StageLayer: View {
    let app: AppModel
    let content: @MainActor (CGSize) -> StageContent?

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

    var body: some View {
        Button {
            app.showLevels()
        } label: {
            Image(systemName: "xmark")
                .font(.headline.weight(.heavy))
                .foregroundStyle(Paper.ink)
                .frame(width: Paper.minimumTarget, height: Paper.minimumTarget)
                .background(Circle().fill(Paper.ground))
        }
        .accessibilityLabel(Words.leave)
    }
}

/// An arrow on the paper, turned to point `angle` radians clockwise from straight ahead.
struct WayArrow: View {
    let angle: Double
    let label: String

    var body: some View {
        Image(systemName: "arrow.up")
            .font(.system(size: 36, weight: .heavy))
            .foregroundStyle(Paper.ink)
            .rotationEffect(.radians(angle))
            .frame(width: Paper.minimumTarget, height: Paper.minimumTarget)
            .background(Circle().fill(Paper.ground))
            .accessibilityLabel(label)
    }
}
#endif

#if os(iOS)
/// A paper button in the prominent style (solid ink) or the secondary one (paper with an ink edge).
struct PaperButton: View {
    let title: String
    let prominent: Bool
    let action: () -> Void

    var body: some View {
        if prominent {
            Button(title, action: action)
                .buttonStyle(PaperButtonStyle())
        } else {
            Button(title, action: action)
                .buttonStyle(PaperSecondaryButtonStyle())
        }
    }
}
#endif

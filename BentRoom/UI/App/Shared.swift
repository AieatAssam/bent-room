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

/// The X in the top left corner of a camera screen. `action` leaves the screen.
struct LeaveButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            PaperDisc {
                Image(systemName: "xmark")
                    .font(.system(size: Paper.leaveGlyph, weight: .heavy))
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
                .font(.system(size: Paper.wayArrowGlyph, weight: .heavy))
                .foregroundStyle(Paper.ink)
                .rotationEffect(.radians(angle))
        }
        .accessibilityLabel(label)
        .accessibilityValue(Words.direction(radians: angle))
    }
}
#endif

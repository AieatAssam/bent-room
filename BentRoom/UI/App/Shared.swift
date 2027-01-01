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
    /// On a note the arrow is an ink disc with a paper arrow, since a paper disc would not show on paper.
    var disc = Disc.paper

    enum Disc { case paper, ink }

    var body: some View {
        VStack(spacing: Paper.arrowWordGap) {
            switch disc {
            case .paper:
                PaperDisc { glyph.foregroundStyle(Paper.ink) }
                PaperDirection(text: Words.direction(radians: angle))
            case .ink:
                glyph.foregroundStyle(Paper.ground)
                    .frame(width: Paper.minimumTarget, height: Paper.minimumTarget)
                    .background(Circle().fill(Paper.ink))
                Text(Words.direction(radians: angle))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Paper.ink)
            }
        }
        .lineLimit(1)
        .fixedSize()
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(Words.direction(radians: angle))
    }

    private var glyph: some View {
        Image(systemName: "arrow.up")
            .font(.system(size: Paper.wayArrowGlyph, weight: .heavy))
            .rotationEffect(.radians(angle))
    }
}

/// The arrow's direction in a word, on a scrap of paper so that it reads over the camera: an arrow that points
/// down the screen could mean the ground or behind.
private struct PaperDirection: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Paper.ink)
            .padding(.horizontal, Paper.buttonLinePadding)
            .background(RoundedRectangle(cornerRadius: Paper.buttonLinePadding).fill(Paper.ground))
    }
}
#endif

#if os(iOS)
import BentAR
import BentRender
import Foundation
import SwiftUI

/// The look of the app: built paper. A flat paper ground, dark ink, and thick cards in the rooms' own
/// wall tones with a darker cut edge underneath. No gradients, blur or drop shadows.
enum Paper {
    /// The depth of the cut edge under a card, in points: the card's thickness on the page.
    static let cutDepth: CGFloat = 6
    /// The corner radius of cards and buttons, in points: crisp, with the edge still visible.
    static let cornerRadius: CGFloat = 14
    /// The smallest side of a tappable control, in points: the system's own minimum.
    static let minimumTarget: CGFloat = 44
    /// The space between two paragraphs of text on paper, in points. Our choice.
    static let paragraphGap: CGFloat = 12
    /// The share of a card's colour that its cut edge keeps. Below one, so the edge reads as darker.
    static let cutShade = 0.7
    /// The edge under a note, which is not a room: a warm grey, darker than the ground.
    static let noteEdge = Color(red: 0.70, green: 0.67, blue: 0.62)

    /// The paper ground: the fog colour of the rooms, so the rooms melt into the page.
    static let ground = colour(linear: SceneBuilder.fogColour)
    /// The ink for all text on paper. About 14 to 1 against the ground.
    static let ink = Color(red: 0.11, green: 0.10, blue: 0.09)

    /// The tone of each level's end card. It is picked by level, not read from the room's walls.
    static func wall(for level: LevelKind) -> WallColour {
        switch level {
        case .loop: .slate
        case .flip: .rose
        case .bent: .teal
        }
    }

    /// The card colour of a room's wall tone. Each keeps at least 8 to 1 contrast with the ink.
    static func wall(_ wall: WallColour) -> Color {
        colour(linear: wall.tone)
    }

    /// The darker edge under a card in `wall`'s tone.
    static func cutEdge(of wall: WallColour) -> Color {
        let srgb = srgbComponents(linear: wall.tone)
        return Color(red: Double(srgb.x) * cutShade, green: Double(srgb.y) * cutShade, blue: Double(srgb.z) * cutShade)
    }

    /// The colour of a linear RGB value, in sRGB, as SwiftUI draws it.
    static func colour(linear value: SIMD3<Float>) -> Color {
        let srgb = srgbComponents(linear: value)
        return Color(red: Double(srgb.x), green: Double(srgb.y), blue: Double(srgb.z))
    }

    /// The sRGB transfer curve, applied to each component of a linear RGB value.
    static func srgbComponents(linear value: SIMD3<Float>) -> SIMD3<Float> {
        SIMD3(encode(value.x), encode(value.y), encode(value.z))
    }

    private static func encode(_ linear: Float) -> Float {
        let c = min(max(linear, 0), 1)
        return c <= 0.0031308 ? 12.92 * c : 1.055 * powf(c, 1 / 2.4) - 0.055
    }
}

/// A card of thick paper: `face` on top, with `edge` showing under it. Text on it is ink.
struct PaperCard<Content: View>: View {
    let face: Color
    let edge: Color
    let content: Content

    init(face: Color, edge: Color, @ViewBuilder content: () -> Content) {
        self.face = face
        self.edge = edge
        self.content = content()
    }

    /// A card in a room's wall tone, with the darker edge of that tone.
    init(wall: WallColour, @ViewBuilder content: () -> Content) {
        self.init(face: Paper.wall(wall), edge: Paper.cutEdge(of: wall), content: content)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            content
        }
        .foregroundStyle(Paper.ink)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: Paper.cornerRadius)
                    .fill(edge)
                    .offset(y: Paper.cutDepth)
                RoundedRectangle(cornerRadius: Paper.cornerRadius)
                    .fill(face)
            }
            // The paper takes no touches, so a touch on it reaches whatever is under the card. Buttons still take theirs.
            .allowsHitTesting(false)
        }
        .padding(.bottom, Paper.cutDepth)
    }
}

/// A paper card that is not a room: the words over the stage, on the ground's own tone.
struct PaperNote<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        PaperCard(face: Paper.ground, edge: Paper.noteEdge) {
            content
        }
    }
}

/// A round paper chip, one minimum target wide, with the same cut edge as a note. It keeps its shape over
/// the camera, where a bare disc would vanish.
struct PaperDisc<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .frame(width: Paper.minimumTarget, height: Paper.minimumTarget)
            .background {
                ZStack(alignment: .top) {
                    Circle()
                        .fill(Paper.noteEdge)
                        .offset(y: Paper.cutDepth)
                    Circle()
                        .fill(Paper.ground)
                }
            }
            .padding(.bottom, Paper.cutDepth)
    }
}

/// Text that scrolls when large type makes it taller than the space it is given, so the buttons under it
/// stay in view. Otherwise it sits at the bottom of that space, just above the buttons, as it always has.
struct PaperScrollText<Content: View>: View {
    let spacing: CGFloat
    let content: Content

    init(spacing: CGFloat, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: spacing) {
                    Spacer(minLength: 0)
                    content
                }
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
        }
    }
}

/// A paper button: solid ink when `prominent`, otherwise paper with an ink edge. The one way buttons are made.
struct PaperButton: View {
    let title: String
    let prominent: Bool
    let action: () -> Void

    var body: some View {
        Button(title, action: action)
            .buttonStyle(PaperButtonStyle(prominent: prominent))
    }
}

private struct PaperButtonStyle: ButtonStyle {
    let prominent: Bool
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline.weight(prominent ? .heavy : .semibold))
            .foregroundStyle(prominent ? Paper.ground : Paper.ink)
            .frame(maxWidth: .infinity, minHeight: Paper.minimumTarget)
            .padding(.horizontal, 16)
            .background {
                RoundedRectangle(cornerRadius: Paper.cornerRadius)
                    .fill(fill(pressed: configuration.isPressed))
            }
            .overlay {
                if !prominent {
                    RoundedRectangle(cornerRadius: Paper.cornerRadius)
                        .stroke(Paper.ink, lineWidth: 2)
                }
            }
            .opacity(isEnabled ? 1 : 0.35)
    }

    private func fill(pressed: Bool) -> Color {
        if prominent {
            return pressed ? Paper.ink.opacity(0.8) : Paper.ink
        }
        return pressed ? Paper.ground.opacity(0.7) : Paper.ground
    }
}
#endif

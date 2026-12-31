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
    /// The share of a card's colour that its cut edge keeps. Below one, so the edge reads as darker.
    static let cutShade = 0.7
    /// The edge under a note, which is not a room: a warm grey, darker than the ground.
    static let noteEdge = Color(red: 0.70, green: 0.67, blue: 0.62)

    /// The paper ground: the fog colour of the rooms, so the rooms melt into the page.
    static let ground = colour(linear: SceneBuilder.fogColour)
    /// The ink for all text on paper. About 14 to 1 against the ground.
    static let ink = Color(red: 0.11, green: 0.10, blue: 0.09)

    /// The wall tone of each level's room, so its card and its room share one colour.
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

/// A card of thick paper in `wall`'s tone, with its cut edge underneath. Text on it is ink.
struct PaperCard<Content: View>: View {
    let wall: WallColour
    let content: Content

    init(wall: WallColour, @ViewBuilder content: () -> Content) {
        self.wall = wall
        self.content = content()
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
                        .fill(Paper.cutEdge(of: wall))
                        .offset(y: Paper.cutDepth)
                    RoundedRectangle(cornerRadius: Paper.cornerRadius)
                        .fill(Paper.wall(wall))
                }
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
        VStack(alignment: .leading, spacing: 8) {
            content
        }
        .foregroundStyle(Paper.ink)
        .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                ZStack(alignment: .top) {
                    RoundedRectangle(cornerRadius: Paper.cornerRadius)
                        .fill(Paper.noteEdge)
                        .offset(y: Paper.cutDepth)
                    RoundedRectangle(cornerRadius: Paper.cornerRadius)
                        .fill(Paper.ground)
                }
            }
            .padding(.bottom, Paper.cutDepth)
    }
}

/// The main button: solid ink with paper text.
struct PaperButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline.weight(.heavy))
            .foregroundStyle(Paper.ground)
            .frame(maxWidth: .infinity, minHeight: Paper.minimumTarget)
            .padding(.horizontal, 16)
            .background(RoundedRectangle(cornerRadius: Paper.cornerRadius)
                .fill(configuration.isPressed ? Paper.ink.opacity(0.8) : Paper.ink))
            .opacity(isEnabled ? 1 : 0.35)
    }
}

/// The secondary button: paper with an ink edge.
struct PaperSecondaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline.weight(.semibold))
            .foregroundStyle(Paper.ink)
            .opacity(isEnabled ? 1 : 0.35)
            .frame(maxWidth: .infinity, minHeight: Paper.minimumTarget)
            .padding(.horizontal, 16)
            .background(RoundedRectangle(cornerRadius: Paper.cornerRadius)
                .fill(configuration.isPressed ? Paper.ground.opacity(0.7) : Paper.ground))
            .overlay(RoundedRectangle(cornerRadius: Paper.cornerRadius)
                .stroke(Paper.ink, lineWidth: 2))
    }
}
#endif

#if canImport(SwiftUI)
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
    /// The space between two paragraphs of text on paper, and between notes on a screen, in points. Our choice.
    static let paragraphGap: CGFloat = 12
    /// The margin between a screen's edge and its words, in points. Our choice.
    static let margin: CGFloat = 20
    /// The margin of a full page of text and buttons, in points. Our choice.
    static let pageMargin: CGFloat = 24
    /// The widest a column of words or a full-width button gets, in points. Our choice: about 65 characters of
    /// body text, past which the eye loses its line. Wider than any phone held upright, so phones are unchanged.
    static let readingWidth: CGFloat = 560
    /// The padding inside a card, and beside a button's words, in points. Our choice.
    static let cardPadding: CGFloat = 16
    /// The padding above and below a button's words, in points. It shows only when large type needs two lines.
    static let buttonLinePadding: CGFloat = 6
    /// The ink edge of a plain button, in points: thick enough to read at a glance. Our choice.
    static let buttonLine: CGFloat = 2
    /// The space between a way arrow and the word under it, in points. Our choice.
    static let arrowWordGap: CGFloat = 2
    /// The share of a button's colour kept while it is disabled. Our choice: still visible, clearly off.
    static let disabledOpacity = 0.35
    /// The share of a prominent button's ink kept while it is pressed. Our choice: a slight dip.
    static let pressedProminentOpacity = 0.8
    /// The share of a plain button's ground kept while it is pressed. Our choice: a slight dip.
    static let pressedPlainOpacity = 0.7
    /// The width of the main button over the play screen, in points. Our choice: about a phone's width in thirds.
    static let playButtonWidth: CGFloat = 260
    /// The width of the hint button over the play screen, in points. Our choice: narrower, as a side control.
    static let hintButtonWidth: CGFloat = 140
    /// The size of the X that leaves a camera screen, in points. Fixed, because the disc round it does not grow.
    static let leaveGlyph: CGFloat = 17
    /// The largest type over the camera. It is below the system's largest, which would cover the real room that
    /// the player is walking in. Our choice.
    static let largestTypeOverCamera = DynamicTypeSize.accessibility2
    /// The side of the way arrow's glyph, in points. Our choice: it fills a minimum-target disc.
    static let wayArrowGlyph: CGFloat = 26
    /// How long the screen takes to change, in seconds. Short enough to feel quick, long enough to hide the cut.
    static let screenFade = 0.25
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
        .padding(Paper.cardPadding)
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

extension View {
    /// Stops this view growing past the reading width, and puts it at `alignment` in the width it is given.
    func paperColumn(alignment: Alignment = .center) -> some View {
        frame(maxWidth: Paper.readingWidth)
            .frame(maxWidth: .infinity, alignment: alignment)
    }
}

/// A full page of words with its buttons underneath. On a phone the buttons are at the bottom, in the thumb's
/// reach. On a large screen that would leave the page empty above them, so there the words and the buttons
/// stay together in the middle.
struct PaperPage<Words: View, Buttons: View>: View {
    let spacing: CGFloat
    let words: Words
    let buttons: Buttons
    @Environment(\.horizontalSizeClass) private var widthClass
    @Environment(\.verticalSizeClass) private var heightClass

    init(spacing: CGFloat, @ViewBuilder words: () -> Words, @ViewBuilder buttons: () -> Buttons) {
        self.spacing = spacing
        self.words = words()
        self.buttons = buttons()
    }

    var body: some View {
        Group {
            if widthClass == .regular, heightClass == .regular {
                // Very large type can still be taller than the screen, and then the words scroll as on a phone.
                ViewThatFits(in: .vertical) {
                    VStack(spacing: spacing) {
                        words
                        buttons
                    }
                    scrolling
                }
                .frame(maxHeight: .infinity)
            } else {
                scrolling
            }
        }
        .paperColumn()
        .padding(Paper.pageMargin)
    }

    private var scrolling: some View {
        VStack(spacing: spacing) {
            PaperScrollText(spacing: spacing) {
                words
            }
            buttons
        }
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

/// A word or two on paper beside buttons, as tall as they are, without their ink edge: it cannot be pressed.
struct PaperLabel: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.headline.weight(.heavy))
            .foregroundStyle(Paper.ink)
            .padding(.vertical, Paper.buttonLinePadding)
            .frame(maxWidth: .infinity, minHeight: Paper.minimumTarget)
            .background {
                RoundedRectangle(cornerRadius: Paper.cornerRadius)
                    .fill(Paper.ground)
                    .allowsHitTesting(false)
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
            .multilineTextAlignment(.center)
            .padding(.vertical, Paper.buttonLinePadding)
            .frame(maxWidth: .infinity, minHeight: Paper.minimumTarget)
            .padding(.horizontal, Paper.cardPadding)
            .background {
                RoundedRectangle(cornerRadius: Paper.cornerRadius)
                    .fill(fill(pressed: configuration.isPressed))
            }
            .overlay {
                if !prominent {
                    RoundedRectangle(cornerRadius: Paper.cornerRadius)
                        .stroke(Paper.ink, lineWidth: Paper.buttonLine)
                }
            }
            .opacity(isEnabled ? 1 : Paper.disabledOpacity)
    }

    private func fill(pressed: Bool) -> Color {
        if prominent {
            return pressed ? Paper.ink.opacity(Paper.pressedProminentOpacity) : Paper.ink
        }
        return pressed ? Paper.ground.opacity(Paper.pressedPlainOpacity) : Paper.ground
    }
}
#endif

#if os(iOS)
import SwiftUI

/// The picture on one card of the tour, drawn in the paper look: flat colours, and thick cut edges on the
/// paper. It has no text and no photographs. VoiceOver reads the card's words instead, so the picture is hidden.
struct TourPicture: View {
    let card: TourCard
    @Environment(\.dynamicTypeSize) private var typeSize

    /// At the accessibility sizes the words need the room, so the picture is kept short.
    private static let accessibilityHeight: CGFloat = 130

    var body: some View {
        Canvas { context, size in
            let sheet = Sheet(size: size)
            switch card {
            case .walking: drawWalking(sheet, &context)
            case .square: drawSquare(sheet, &context)
            case .edge: drawEdge(sheet, &context)
            case .note: drawNote(sheet, &context)
            }
        }
        .aspectRatio(4 / 3, contentMode: .fit)
        .frame(maxWidth: 420, maxHeight: typeSize.isAccessibilitySize ? Self.accessibilityHeight : .infinity)
        .accessibilityHidden(true)
    }

    // MARK: Card 1: a person from behind, with a doorway in the tablet

    private func drawWalking(_ s: Sheet, _ c: inout GraphicsContext) {
        s.fill(&c, s.rect(0, 0, 400, 300), Picture.floor)
        // The person, from behind: a head, a body and two legs, with the arm up to the tablet.
        s.fill(&c, s.ellipse(114, 44, 52, 52), Picture.ink)
        s.fill(&c, s.rounded(100, 100, 80, 150, 30), Picture.ink)
        s.fill(&c, s.rounded(106, 236, 30, 52, 8), Picture.ink)
        s.fill(&c, s.rounded(160, 236, 30, 52, 8), Picture.ink)
        s.stroke(&c, s.line(CGPoint(x: 108, y: 128), CGPoint(x: 96, y: 196)), Picture.ink, width: 18)
        s.stroke(&c, s.line(CGPoint(x: 178, y: 128), CGPoint(x: 226, y: 96)), Picture.ink, width: 18)
        // The tablet, with its screen turned to us: an outer doorway, and another inside it.
        s.fill(&c, s.rounded(226, 30, 92, 124, 10), Picture.ink)
        s.fill(&c, s.rounded(233, 37, 78, 110, 5), Paper.wall(.teal))
        s.fill(&c, s.rounded(250, 56, 42, 82, 4), Picture.doorway)
        s.fill(&c, s.rounded(263, 72, 16, 52, 3), Picture.ground)
    }

    // MARK: Card 2: a tablet pointed at the blue square on the ground

    private func drawSquare(_ s: Sheet, _ c: inout GraphicsContext) {
        s.fill(&c, s.rect(0, 0, 400, 300), Picture.floor)
        let square = Quad(a: CGPoint(x: 118, y: 150), b: CGPoint(x: 282, y: 150),
                          c: CGPoint(x: 344, y: 282), d: CGPoint(x: 56, y: 282))
        s.fill(&c, s.polygon(square.corners), Picture.squareBlue)
        // The square's two lines each way, splitting it into its four cells.
        s.stroke(&c, s.line(square.at(0.5, 0), square.at(0.5, 1)), Picture.white, width: 4)
        s.stroke(&c, s.line(square.at(0, 0.5), square.at(1, 0.5)), Picture.white, width: 4)
        s.stroke(&c, s.polygon(square.corners), Picture.white, width: 4)
        // The beam from the tablet to the square, then the tablet itself, tipped down toward it.
        s.stroke(&c, s.line(CGPoint(x: 232, y: 98), CGPoint(x: 200, y: 206)), Picture.ink, width: 3, dash: [7, 7])
        let tablet = Quad(a: CGPoint(x: 186, y: 18), b: CGPoint(x: 302, y: 36),
                          c: CGPoint(x: 286, y: 106), d: CGPoint(x: 170, y: 88))
        s.fill(&c, s.polygon(tablet.corners), Picture.ink)
        let screen = Quad(a: tablet.at(0.08, 0.12), b: tablet.at(0.92, 0.12),
                          c: tablet.at(0.92, 0.88), d: tablet.at(0.08, 0.88))
        s.fill(&c, s.polygon(screen.corners), Picture.ground)
    }

    // MARK: Card 3: the real world on one side, and the rooms fading at the edge on the other

    private func drawEdge(_ s: Sheet, _ c: inout GraphicsContext) {
        s.fill(&c, s.rect(0, 0, 400, 300), Picture.floor)
        // Left: a finger on a tablet that shows a tree and a house.
        s.fill(&c, s.rounded(30, 36, 140, 200, 14), Picture.ink)
        s.fill(&c, s.rounded(38, 44, 124, 188, 6), Picture.sky)
        s.fill(&c, s.rect(38, 196, 124, 36), Picture.grass)
        s.fill(&c, s.rect(68, 150, 12, 48), Picture.trunk)
        s.fill(&c, s.ellipse(44, 96, 62, 62), Picture.leaves)
        s.fill(&c, s.rect(104, 150, 50, 46), Paper.wall(.rose))
        s.fill(&c, s.polygon([CGPoint(x: 98, y: 152), CGPoint(x: 129, y: 120), CGPoint(x: 160, y: 152)]), Picture.ink)
        s.stroke(&c, s.line(CGPoint(x: 192, y: 262), CGPoint(x: 134, y: 196)), Picture.skin, width: 18)
        // Divider: the cut line between the two halves.
        s.fill(&c, s.rect(197, 0, 6, 300), Picture.noteEdge)
        // Right: a tablet with a room on its screen. The right part of the room is faded out.
        s.fill(&c, s.rounded(230, 36, 140, 200, 14), Picture.ink)
        s.fill(&c, s.rounded(238, 44, 124, 188, 6), Paper.wall(.teal))
        s.fill(&c, s.rect(238, 176, 124, 56), Paper.wall(.slate))
        s.fill(&c, s.rounded(276, 98, 36, 78, 4), Picture.doorway)
        s.fill(&c, s.rect(300, 44, 62, 188), Picture.ground.opacity(0.85))
        s.stroke(&c, s.line(CGPoint(x: 300, y: 44), CGPoint(x: 300, y: 232)), Picture.ink, width: 3, dash: [6, 6])
    }

    // MARK: Card 4: the note's round arrow, over the doorway with the key behind it

    private func drawNote(_ s: Sheet, _ c: inout GraphicsContext) {
        s.fill(&c, s.rect(0, 0, 400, 300), Picture.floor)
        s.fill(&c, s.rounded(100, 14, 200, 272, 18), Picture.ink)
        s.fill(&c, s.rounded(110, 24, 180, 252, 8), Paper.wall(.slate))
        // The paper note at the top, with its cut edge.
        s.fill(&c, s.rounded(124, 42, 152, 80, 8), Picture.noteEdge)
        s.fill(&c, s.rounded(124, 36, 152, 80, 8), Picture.ground)
        let centre = CGPoint(x: 200, y: 74)
        let arc = (0...24).map { step -> CGPoint in
            let angle = (200 + 180 * Double(step) / 24) * Double.pi / 180
            return CGPoint(x: centre.x + 28 * cos(angle), y: centre.y + 28 * sin(angle))
        }
        s.stroke(&c, s.polyline(arc), Picture.ink, width: 7)
        s.fill(&c, s.arrowHead(tip: arc[arc.count - 1], direction: CGPoint(x: -sin(20 * Double.pi / 180),
                                                                         y: cos(20 * Double.pi / 180))), Picture.ink)
        // The doorway, with the orange key standing in the opening behind it.
        s.fill(&c, s.rounded(170, 140, 60, 124, 26), Picture.ink)
        s.fill(&c, s.rounded(178, 148, 44, 116, 20), Picture.doorway)
        s.stroke(&c, s.ellipse(190, 186, 20, 20), Picture.key, width: 6)
        s.fill(&c, s.rect(206, 193, 34, 6), Picture.key)
        s.fill(&c, s.rect(228, 199, 6, 10), Picture.key)
        s.fill(&c, s.rect(236, 199, 6, 10), Picture.key)
    }
}

/// The colours of the tour's pictures. The rooms' own tones come from `Paper.wall`.
private enum Picture {
    static let ground = Paper.ground
    static let ink = Paper.ink
    static let noteEdge = Paper.noteEdge
    static let floor = Color(red: 0.80, green: 0.76, blue: 0.68)
    static let doorway = Color(red: 0.20, green: 0.18, blue: 0.17)
    static let squareBlue = Color(red: 0.25, green: 0.52, blue: 0.96)
    static let white = Color(red: 0.97, green: 0.97, blue: 0.95)
    static let sky = Color(red: 0.72, green: 0.84, blue: 0.93)
    static let grass = Color(red: 0.62, green: 0.76, blue: 0.56)
    static let leaves = Color(red: 0.30, green: 0.58, blue: 0.34)
    static let trunk = Color(red: 0.45, green: 0.30, blue: 0.18)
    static let skin = Color(red: 0.93, green: 0.76, blue: 0.64)
    static let key = Color(red: 0.96, green: 0.55, blue: 0.12)
}

/// Four corners in picture units, with any point inside them found by its position along each side.
private struct Quad {
    let a: CGPoint
    let b: CGPoint
    let c: CGPoint
    let d: CGPoint

    var corners: [CGPoint] {
        [a, b, c, d]
    }

    /// `u` runs from the left side to the right, `v` from the top to the bottom.
    func at(_ u: CGFloat, _ v: CGFloat) -> CGPoint {
        let top = CGPoint(x: a.x + (b.x - a.x) * u, y: a.y + (b.y - a.y) * u)
        let bottom = CGPoint(x: d.x + (c.x - d.x) * u, y: d.y + (c.y - d.y) * u)
        return CGPoint(x: top.x + (bottom.x - top.x) * v, y: top.y + (bottom.y - top.y) * v)
    }
}

/// The picture's drawing space: 400 by 300 units, scaled to the canvas. Each helper fills or strokes one shape.
private struct Sheet {
    static let width: CGFloat = 400

    let size: CGSize

    private var unit: CGFloat {
        size.width / Sheet.width
    }

    private func point(_ p: CGPoint) -> CGPoint {
        CGPoint(x: p.x * unit, y: p.y * unit)
    }

    func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> Path {
        Path(CGRect(x: x * unit, y: y * unit, width: w * unit, height: h * unit))
    }

    func rounded(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ radius: CGFloat) -> Path {
        Path(roundedRect: CGRect(x: x * unit, y: y * unit, width: w * unit, height: h * unit),
             cornerRadius: radius * unit)
    }

    func ellipse(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: x * unit, y: y * unit, width: w * unit, height: h * unit))
    }

    func polygon(_ points: [CGPoint]) -> Path {
        var path = Path()
        for (index, p) in points.enumerated() {
            if index == 0 {
                path.move(to: point(p))
            } else {
                path.addLine(to: point(p))
            }
        }
        path.closeSubpath()
        return path
    }

    func polyline(_ points: [CGPoint]) -> Path {
        var path = Path()
        for (index, p) in points.enumerated() {
            if index == 0 {
                path.move(to: point(p))
            } else {
                path.addLine(to: point(p))
            }
        }
        return path
    }

    func line(_ from: CGPoint, _ to: CGPoint) -> Path {
        polyline([from, to])
    }

    /// A triangle whose tip is at `tip`, pointing along `direction` (a unit vector).
    func arrowHead(tip: CGPoint, direction: CGPoint) -> Path {
        let normal = CGPoint(x: -direction.y, y: direction.x)
        let base = CGPoint(x: tip.x - direction.x * 12, y: tip.y - direction.y * 12)
        return polygon([
            CGPoint(x: tip.x + direction.x * 2, y: tip.y + direction.y * 2),
            CGPoint(x: base.x + normal.x * 10, y: base.y + normal.y * 10),
            CGPoint(x: base.x - normal.x * 10, y: base.y - normal.y * 10),
        ])
    }

    func fill(_ c: inout GraphicsContext, _ path: Path, _ colour: Color) {
        c.fill(path, with: .color(colour))
    }

    func stroke(_ c: inout GraphicsContext, _ path: Path, _ colour: Color, width: CGFloat,
                dash: [CGFloat] = []) {
        c.stroke(path, with: .color(colour),
                 style: StrokeStyle(lineWidth: width * unit, lineCap: .round, lineJoin: .round,
                                    dash: dash.map { $0 * unit }))
    }
}
#endif

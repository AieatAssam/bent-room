#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
@testable import BentUI
import SwiftUI
import XCTest

/// Lays the paper views out in windows of phone and iPad sizes, and checks where they end up.
@MainActor
final class PaperLayoutTests: XCTestCase {
    /// Widths of an iPhone SE, an iPhone Pro Max, an iPad mini and a 13-inch iPad, in points.
    private let phoneWidths: [CGFloat] = [375, 440]
    private let padWidths: [CGFloat] = [744, 1032]

    func testAColumnFillsAPhoneAndStopsAtTheReadingWidthOnAnIPad() {
        for width in phoneWidths {
            let frame = layOut(in: CGSize(width: width, height: 200)) { $0.paperColumn() }
            XCTAssertEqual(frame.width, width, accuracy: 0.5)
        }
        for width in padWidths {
            let frame = layOut(in: CGSize(width: width, height: 200)) { $0.paperColumn() }
            XCTAssertEqual(frame.width, Paper.readingWidth, accuracy: 0.5)
            XCTAssertEqual(frame.midX, width / 2, accuracy: 0.5, "the column is centred")
        }
    }

    func testALeadingColumnStaysAtTheLeftEdge() {
        let frame = layOut(in: CGSize(width: 1032, height: 200)) { $0.paperColumn(alignment: .leading) }
        XCTAssertEqual(frame.minX, 0, accuracy: 0.5)
        XCTAssertEqual(frame.width, Paper.readingWidth, accuracy: 0.5)
    }

    func testThePagesButtonIsAtTheBottomOfAPhoneAndBesideTheWordsOnAnIPad() {
        let phone = buttonFrame(in: CGSize(width: 375, height: 667), sizeClass: .compact, wordsHeight: 100)
        XCTAssertEqual(phone.maxY, 667 - Paper.pageMargin, accuracy: 0.5)

        let pad = buttonFrame(in: CGSize(width: 1032, height: 1376), sizeClass: .regular, wordsHeight: 100)
        // The words, the gap and the button, centred together.
        XCTAssertEqual(pad.maxY, 1376 / 2 + (100 + Paper.margin + 50) / 2, accuracy: 0.5)
    }

    func testThePagesButtonStaysOnAnIPadWhenTheWordsAreTallerThanTheScreen() {
        let pad = buttonFrame(in: CGSize(width: 744, height: 1133), sizeClass: .regular, wordsHeight: 3000)
        XCTAssertEqual(pad.maxY, 1133 - Paper.pageMargin, accuracy: 0.5)
    }

    /// The frame of a page's 50-point button, in a page of `size` whose words are `wordsHeight` tall.
    private func buttonFrame(in size: CGSize, sizeClass: UserInterfaceSizeClass, wordsHeight: CGFloat) -> CGRect {
        let found = Found()
        show(in: size) {
            PaperPage(spacing: Paper.margin) {
                Color.clear.frame(height: wordsHeight)
            } buttons: {
                Color.clear.frame(height: 50).reportFrame(to: found)
            }
            .environment(\.horizontalSizeClass, sizeClass)
            .environment(\.verticalSizeClass, .regular)
        }
        return found.frame
    }

    /// The frame that a view which takes all the width it is offered gets, once `place` has been applied to it.
    private func layOut(in size: CGSize, place: (AnyView) -> some View) -> CGRect {
        let found = Found()
        show(in: size) { place(AnyView(Color.clear.reportFrame(to: found))) }
        return found.frame
    }

    private func show(in size: CGSize, @ViewBuilder _ content: () -> some View) {
        let host = NSHostingView(rootView: content().frame(width: size.width, height: size.height)
            .coordinateSpace(name: "page"))
        host.frame = CGRect(origin: .zero, size: size)
        host.layoutSubtreeIfNeeded()
    }
}

/// Where a view was laid out, filled in during layout.
@MainActor
private final class Found {
    var frame = CGRect.null
}

private extension View {
    @MainActor
    func reportFrame(to found: Found) -> some View {
        background(GeometryReader { proxy in
            let _ = found.frame = proxy.frame(in: .named("page"))
            Color.clear
        })
    }
}
#endif

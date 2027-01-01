@testable import BentUI
import XCTest

@MainActor
final class TourModelTests: XCTestCase {
    func testTheCardsAreFourInOrder() {
        XCTAssertEqual(TourCard.allCases, [.walking, .square, .edge, .note])
        XCTAssertEqual(TourCard.allCases.map(\.number), [1, 2, 3, 4])
    }

    func testNextGoesThroughTheCardsAndBackGoesBack() {
        var done = 0
        let tour = TourModel { done += 1 }
        XCTAssertEqual(tour.card, .walking)
        tour.next()
        XCTAssertEqual(tour.card, .square)
        tour.next()
        XCTAssertEqual(tour.card, .edge)
        tour.back()
        XCTAssertEqual(tour.card, .square)
        tour.back()
        tour.back()
        XCTAssertEqual(tour.card, .walking, "the first card stays the first")
        XCTAssertEqual(done, 0)
    }

    func testOnlyTheLastCardIsLast() {
        let tour = TourModel {}
        for card in TourCard.allCases.dropLast() {
            XCTAssertEqual(tour.card, card)
            XCTAssertFalse(tour.isLast)
            tour.next()
        }
        XCTAssertTrue(tour.isLast)
    }

    func testNextOnTheLastCardFinishesTheTourOnce() {
        var done = 0
        let tour = TourModel { done += 1 }
        for _ in TourCard.allCases {
            tour.next()
        }
        XCTAssertEqual(done, 1)
        XCTAssertEqual(tour.card, .note, "the last card stays on screen")
    }

    func testSkipFinishesTheTourFromEveryCard() {
        for stop in TourCard.allCases {
            var done = 0
            let tour = TourModel { done += 1 }
            while tour.card != stop {
                tour.next()
            }
            tour.skip()
            XCTAssertEqual(done, 1, "skipping on \(stop) finishes the tour once")
        }
    }

    func testEachCardHasItsOwnWords() {
        XCTAssertEqual(Set(TourCard.allCases.map(\.words)).count, 4)
        XCTAssertEqual(TourCard.square.words, Words.tourSquare)
    }
}

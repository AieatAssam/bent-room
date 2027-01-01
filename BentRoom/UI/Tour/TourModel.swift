import Observation

/// The four cards of "How to play", in order. Each card's words are in `Words`.
public enum TourCard: Int, CaseIterable {
    case walking, square, edge, note

    /// The card's line, in words.
    public var words: String {
        switch self {
        case .walking: Words.tourWalking
        case .square: Words.tourSquare
        case .edge: Words.tourEdge
        case .note: Words.tourNote
        }
    }

    /// The card's place in the tour, counted from 1.
    public var number: Int { rawValue + 1 }
}

/// Where the player is in the tour. Finishing it and skipping it do the same thing: `onDone` is called once.
@MainActor
@Observable
public final class TourModel {
    public private(set) var card: TourCard = .walking
    @ObservationIgnored private let onDone: () -> Void

    public init(onDone: @escaping () -> Void) {
        self.onDone = onDone
    }

    /// Whether the card on screen is the last one, where "Next" becomes "Choose a level".
    public var isLast: Bool {
        card == TourCard.allCases.last
    }

    /// Goes to the next card. On the last card, the tour is done.
    public func next() {
        guard !isLast else {
            onDone()
            return
        }
        card = TourCard(rawValue: card.rawValue + 1) ?? card
    }

    /// Goes back one card. The first card stays.
    public func back() {
        card = TourCard(rawValue: card.rawValue - 1) ?? card
    }

    /// The player leaves the tour from any card.
    public func skip() {
        onDone()
    }
}

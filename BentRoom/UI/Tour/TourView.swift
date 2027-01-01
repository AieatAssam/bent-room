#if os(iOS)
import SwiftUI

/// One card of "How to play": its picture, its one line of words, the dots that show where it is, and the
/// button that goes on. Skip is on every card but the last, where it is not needed.
struct TourView: View {
    let model: TourModel

    var body: some View {
        PaperPage(spacing: Paper.pageMargin) {
            VStack(spacing: Paper.pageMargin) {
                TourPicture(card: model.card)
                VStack(alignment: .leading, spacing: Paper.paragraphGap) {
                    Text(model.card.words)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Paper.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    positionDots
                        .frame(maxWidth: .infinity)
                }
            }
        } buttons: {
            PaperButton(title: model.isLast ? Words.tourChooseLevel : Words.tourNext, prominent: true) {
                model.next()
            }
            if !model.isLast {
                PaperButton(title: Words.tourSkip, prominent: false) {
                    model.skip()
                }
            }
        }
        // VoiceOver reads each new card's words, as the play screen does for its own words.
        .onAppear {
            announce(PlayAnnouncer.Speech(text: model.card.words, urgent: false))
        }
        .onChange(of: model.card) { _, card in
            announce(PlayAnnouncer.Speech(text: card.words, urgent: false))
        }
    }

    /// Four small dots, one per card, with the current one filled in. VoiceOver reads the position alone.
    private var positionDots: some View {
        HStack(spacing: 10) {
            ForEach(TourCard.allCases, id: \.self) { card in
                Circle()
                    .fill(card == model.card ? Paper.ink : Paper.noteEdge)
                    .frame(width: 10, height: 10)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Words.cardPosition(model.card.number, of: TourCard.allCases.count))
    }
}
#endif

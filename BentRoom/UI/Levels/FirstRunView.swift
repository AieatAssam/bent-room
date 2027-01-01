#if os(iOS)
import SwiftUI

/// The safety note, shown once before the first game.
struct FirstRunView: View {
    let app: AppModel

    var body: some View {
        PaperPage(spacing: Paper.pageMargin) {
            VStack(alignment: .leading, spacing: Paper.paragraphGap) {
                Text(Words.firstRunIntro)
                Text(Words.firstRun)
            }
            .font(.title3.weight(.semibold))
            .foregroundStyle(Paper.ink)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        } buttons: {
            PaperButton(title: Words.firstRunOK, prominent: true) {
                app.dismissFirstRun()
            }
        }
    }
}
#endif

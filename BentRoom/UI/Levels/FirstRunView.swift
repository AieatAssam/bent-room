#if os(iOS)
import SwiftUI

/// The safety note, shown once before the first game.
struct FirstRunView: View {
    let app: AppModel

    var body: some View {
        VStack(spacing: 24) {
            PaperScrollText(spacing: 24) {
                VStack(spacing: Paper.paragraphGap) {
                    Text(Words.firstRunIntro)
                    Text(Words.firstRun)
                }
                .font(.title3.weight(.semibold))
                .foregroundStyle(Paper.ink)
                .fixedSize(horizontal: false, vertical: true)
            }
            PaperButton(title: Words.firstRunOK, prominent: true) {
                app.dismissFirstRun()
            }
        }
        .padding(24)
    }
}
#endif

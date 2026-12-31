#if os(iOS)
import SwiftUI

/// The safety note, shown once before the first game.
struct FirstRunView: View {
    let app: AppModel

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            PaperNote {
                Text(Words.firstRun)
                    .font(.title3.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button(Words.firstRunOK) {
                app.dismissFirstRun()
            }
            .buttonStyle(PaperButtonStyle())
        }
        .padding(24)
    }
}
#endif

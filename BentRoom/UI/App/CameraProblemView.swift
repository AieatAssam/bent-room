#if os(iOS)
import BentAR
import SwiftUI
import UIKit

/// Why the camera cannot run, in one line, with a way back to the list. A denied camera also offers Settings.
struct CameraProblemView: View {
    let app: AppModel
    let problem: CameraProblem

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            PaperNote {
                Text(line)
                    .font(.title3.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if problem == .denied {
                Button(Words.openSettings) {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                .buttonStyle(PaperButtonStyle())
            }
            Button(Words.levels) {
                app.showLevels()
            }
            .buttonStyle(PaperSecondaryButtonStyle())
        }
        .padding(24)
    }

    private var line: String {
        switch problem {
        case .denied: Words.cameraDenied
        case .unsupported: Words.unsupportedDevice
        case .failed: Words.cameraFailed
        }
    }
}
#endif

#if os(iOS)
import BentAR
import SwiftUI
import UIKit

/// Why the camera cannot run, in one line, with a way back to the list. A denied camera also offers Settings.
struct CameraProblemView: View {
    let app: AppModel
    let problem: CameraProblem

    var body: some View {
        VStack(spacing: Paper.margin) {
            PaperScrollText(spacing: Paper.margin) {
                Text(line)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Paper.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if problem == .denied {
                PaperButton(title: Words.openSettings, prominent: true) {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
            }
            PaperButton(title: Words.levels, prominent: false) {
                app.showLevels()
            }
        }
        .padding(Paper.pageMargin)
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

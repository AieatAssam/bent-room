#if os(iOS)
import BentAR
import BentLevels
import SwiftUI

/// The level list: the three levels, Mirror Hands under Flip, and the Wander group once Bent is finished.
struct LevelListView: View {
    let app: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(Words.gameName)
                    .font(.largeTitle.weight(.heavy))
                    .fixedSize(horizontal: false, vertical: true)
                PaperButton(title: Words.howToPlay, prominent: false) {
                    app.openTour()
                }
                guideSwitch
                ForEach(LevelKind.allCases, id: \.self) { level in
                    Button {
                        app.chooseLevel(level, mode: .story)
                    } label: {
                        LevelCard(level: level, finished: app.progress.progress.hasCompleted(level))
                    }
                    .buttonStyle(.plain)
                    if level == .flip {
                        mirrorHandsEntry
                    }
                }
                if app.progress.progress.wanderingUnlocked {
                    wanderGroup
                }
            }
            .paperColumn()
            .padding(Paper.margin)
        }
    }

    /// The guide switch: on, the arrows show what comes next. Remembered between launches.
    private var guideSwitch: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(isOn: Binding(get: { app.progress.guideOn }, set: { app.progress.setGuideOn($0) })) {
                Text(Words.guideName)
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(Paper.ink)
            }
            .toggleStyle(.switch)
            .tint(Paper.ink)
            .frame(minHeight: Paper.minimumTarget)
            .padding(.horizontal, Paper.cardPadding)
            .background {
                RoundedRectangle(cornerRadius: Paper.cornerRadius)
                    .stroke(Paper.ink, lineWidth: Paper.buttonLine)
            }
            Text(Words.guideLine)
                .font(.subheadline)
                .foregroundStyle(Paper.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var mirrorHandsEntry: some View {
        VStack(alignment: .leading, spacing: 6) {
            PaperButton(title: Words.mirrorHandsName, prominent: false) {
                app.openMirrorHands()
            }
            Text(Words.mirrorHandsLine)
                .font(.subheadline)
                .foregroundStyle(Paper.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var wanderGroup: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(Words.wanderGroup)
                .font(.title2.weight(.heavy))
            Text(Words.wanderLine)
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(LevelKind.allCases, id: \.self) { level in
                PaperButton(title: Words.levelName(level), prominent: false) {
                    app.chooseLevel(level, mode: .wander)
                }
                .accessibilityLabel(Words.wander(level))
            }
        }
    }
}

/// One level as a card in its room's wall tone, with its name, its line, and a check mark once finished.
private struct LevelCard: View {
    let level: LevelKind
    let finished: Bool

    var body: some View {
        PaperCard(wall: Paper.wall(for: level)) {
            HStack(alignment: .firstTextBaseline) {
                Text(Words.levelName(level))
                    .font(.largeTitle.weight(.heavy))
                Spacer()
                if finished {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title)
                        .accessibilityLabel(Words.finished)
                }
            }
            Text(Words.levelLine(level))
                .font(.body.weight(.medium))
                .fixedSize(horizontal: false, vertical: true)
        }
        .contentShape(Rectangle())
    }
}
#endif

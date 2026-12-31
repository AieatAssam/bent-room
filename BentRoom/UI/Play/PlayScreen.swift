#if os(iOS)
import BentAR
import BentLevels
import SwiftUI

/// The play screen: the stage full screen, with the words over it. Touching anywhere that is not a button
/// shows the real room for as long as the touch lasts, and a cancelled touch always ends it.
struct PlayScreen: View {
    let app: AppModel
    let model: PlayModel
    /// Whether a touch is holding the screen. Reset by the system when a touch is cancelled.
    @GestureState private var holding = false
    /// The peek hint shows for the first few seconds of play only.
    @State private var showPeekHint = true

    var body: some View {
        ZStack {
            StageLayer(app: app) { model.content(viewportSize: $0) }
            Color.clear
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).updating($holding) { _, state, _ in
                    state = true
                })
                .ignoresSafeArea()
            words
        }
        .onChange(of: holding) { _, isHolding in
            model.setPeeking(isHolding)
            if isHolding {
                app.progress.markPeeked()
            }
        }
        .task {
            try? await Task.sleep(for: PlayScreen.peekHintDuration)
            showPeekHint = false
        }
    }

    /// The peek hint is shown for this long from the start of play: six seconds.
    static let peekHintDuration: Duration = .seconds(6)

    private var words: some View {
        VStack(spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                LeaveButton(app: app)
                if let objective = model.hud?.objective {
                    PaperNote {
                        Text(objective)
                            .font(.headline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            if let message = model.hud?.message {
                PaperNote {
                    Text(message)
                        .font(.body.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if showPeekHint && !app.progress.hasPeeked {
                PaperNote {
                    Text(Words.peekHint)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer()
            notice
            Spacer()
            if model.isBuilding {
                PaperNote {
                    Text(Words.building)
                        .font(.headline)
                }
            }
            if model.completed {
                endCard
            }
            bottomRow
        }
        .padding(20)
    }

    @ViewBuilder
    private var notice: some View {
        if let text = model.hud?.notice {
            VStack(spacing: 12) {
                if let arrow = model.hud?.returnArrow {
                    WayArrow(angle: arrow, label: Words.wayBack)
                }
                PaperNote {
                    Text(text)
                        .font(.title2.weight(.heavy))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    /// The action button sits at the bottom centre, and the hint toggle at the bottom right.
    private var bottomRow: some View {
        ZStack {
            if let verb = model.hud?.action {
                PaperButton(title: verb, prominent: true) {
                    model.tap(.primary)
                }
                .frame(maxWidth: 260)
            }
            HStack {
                Spacer()
                if let hint = model.hud?.hint {
                    hintControl(on: hint)
                }
            }
        }
    }

    private func hintControl(on: Bool) -> some View {
        HStack(spacing: 8) {
            if on, let compass = model.hud?.compassArrow {
                WayArrow(angle: compass, label: Words.wayToGo)
            }
            PaperButton(title: Words.hint, prominent: on) {
                model.tap(.toggleHint)
            }
            .frame(maxWidth: 140)
        }
    }

    /// The level's end line, the next level if there is one, and the list. After Bent, wandering opens.
    private var endCard: some View {
        PaperCard(wall: Paper.wall(for: model.level)) {
            Text(Words.endCard(model.level))
                .font(.title3.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
            if model.level == .bent {
                Text(Words.wandering)
                    .font(.body)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let next = AppModel.nextLevel(after: model.level) {
                Button(Words.next) {
                    app.chooseLevel(next, mode: .story)
                }
                .buttonStyle(PaperButtonStyle())
            }
            Button(Words.levels) {
                app.showLevels()
            }
            .buttonStyle(PaperSecondaryButtonStyle())
        }
    }
}
#endif

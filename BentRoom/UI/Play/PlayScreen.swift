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
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ZStack {
            StageLayer(app: app) { model.content(viewportSize: $0) }
            // Takes touches right to the screen's edges, which the words' safe area leaves out.
            Color.clear
                .contentShape(Rectangle())
                .ignoresSafeArea()
            words
        }
        .overlay(alignment: .bottomLeading) {
            heldKey
        }
        // Simultaneous, so that the buttons still take their taps while a touch on them also peeks.
        .simultaneousGesture(DragGesture(minimumDistance: 0).updating($holding) { _, state, _ in
            state = true
        })
        .onChange(of: holding) { _, isHolding in
            if model.setPeeking(isHolding) {
                app.progress.markPeeked()
            }
        }
    }

    /// The held key is drawn by Metal, where VoiceOver cannot see it. This element sits over its tile, in the
    /// tile's own place and size, and takes no touches.
    @ViewBuilder
    private var heldKey: some View {
        if model.showsHeldKey {
            Color.clear
                .frame(width: StageRenderer.tileSide, height: StageRenderer.tileSide)
                .accessibilityElement()
                .accessibilityLabel(Words.keyInHand)
                .allowsHitTesting(false)
                .padding(.leading, StageRenderer.tileLeft)
                .padding(.bottom, StageRenderer.tileBottom)
                // StageRenderer measures the tile from the edges of the whole view, not from the safe area.
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                .ignoresSafeArea()
        }
    }

    /// The words over the stage. Only the buttons take touches, so a touch on a note still peeks. The words stop
    /// growing at `Paper.largestTypeOverCamera`.
    private var words: some View {
        VStack(spacing: Paper.paragraphGap) {
            HStack(alignment: .top, spacing: Paper.paragraphGap) {
                if !model.completed {
                    LeaveButton {
                        model.press { model.requestLeave(app.showLevels) }
                    }
                }
                if typeSize.isAccessibilitySize {
                    if let way = model.hud?.wayArrow {
                        WayArrow(angle: way, label: Words.wayToGo)
                            .allowsHitTesting(false)
                    }
                } else {
                    objectiveNote
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // The largest text needs the whole width, so the note goes below the button and the arrow.
            if typeSize.isAccessibilitySize {
                objectiveNote
            }
            if let message = model.hud?.message {
                PaperNote {
                    Text(message)
                        .font(.body.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .paperColumn(alignment: .leading)
                .allowsHitTesting(false)
            }
            if let line = model.passingLine {
                PaperNote {
                    Text(Words.passingLine(line))
                        .font(.headline)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .paperColumn(alignment: .leading)
                .allowsHitTesting(false)
            }
            Spacer()
            notice
            if model.hud?.offersPlaceAgain == true {
                PaperButton(title: model.placeAgainTitle, prominent: false) {
                    model.press { model.placeAgain() }
                }
                .frame(maxWidth: Paper.playButtonWidth)
            }
            Spacer()
            if model.isBuilding {
                PaperNote {
                    Text(Words.building)
                        .font(.headline)
                }
                .paperColumn()
                .allowsHitTesting(false)
            }
            if model.completed, !model.needsRecheck {
                endCard
                    .paperColumn()
            }
            if model.showsLeaveCard {
                leaveCard
                    .paperColumn()
            }
            if model.needsRecheck {
                recheckRow
            } else if !model.confirmingLeave {
                bottomRow
            }
        }
        .padding(Paper.margin)
        .dynamicTypeSize(...Paper.largestTypeOverCamera)
    }

    /// What to do now, with the arrow beside it unless the text is so large that the arrow stands above.
    @ViewBuilder
    private var objectiveNote: some View {
        if let objective = model.hud?.objective {
            PaperNote {
                HStack(spacing: Paper.paragraphGap) {
                    if !typeSize.isAccessibilitySize, let way = model.hud?.wayArrow {
                        WayArrow(angle: way, label: Words.wayToGo, disc: .ink)
                    }
                    Text(objective)
                        .font(.headline)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .paperColumn(alignment: .leading)
            .allowsHitTesting(false)
        }
    }

    @ViewBuilder
    private var notice: some View {
        if let text = model.noticeText {
            VStack(spacing: Paper.paragraphGap) {
                if let arrow = model.hud?.returnArrow {
                    WayArrow(angle: arrow, label: model.roomsShowing ? Words.wayBack : Words.wayToGo)
                }
                PaperNote {
                    Text(text)
                        .font(.title2.weight(.heavy))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .paperColumn()
            .allowsHitTesting(false)
        }
    }

    /// While the space must be checked, the two answers. Outside the notice, so they can be pressed.
    private var recheckRow: some View {
        VStack(spacing: Paper.paragraphGap) {
            PaperButton(title: Words.itsFine, prominent: true) {
                model.press { model.confirmSpace() }
            }
            .disabled(!model.canConfirmSpace)
            PaperButton(title: model.placeAgainTitle, prominent: false) {
                model.press { model.placeAgain() }
            }
        }
        .frame(maxWidth: Paper.playButtonWidth)
    }

    /// The action button sits at the bottom centre, and the hint toggle at the bottom right.
    private var bottomRow: some View {
        ZStack {
            if let verb = model.hud?.action {
                PaperButton(title: verb, prominent: true) {
                    model.press { model.tap(.primary) }
                }
                .frame(maxWidth: Paper.playButtonWidth)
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
        PaperButton(title: on ? Words.hideWay : Words.showWay, prominent: false) {
            model.press { model.tap(.toggleHint) }
        }
        .accessibilityAddTraits(on ? .isSelected : [])
        .frame(maxWidth: typeSize.isAccessibilitySize ? Paper.playButtonWidth : Paper.hintButtonWidth)
    }

    /// Asks before a level with progress is left. A paper note rather than an alert, so that holding the screen
    /// still shows the real room, and the safety notices stay up.
    private var leaveCard: some View {
        PaperNote {
            Text(Words.leaveQuestion)
                .font(.headline)
                .fixedSize(horizontal: false, vertical: true)
                .allowsHitTesting(false)
            PaperButton(title: Words.keepPlaying, prominent: true) {
                model.press { model.keepPlaying() }
            }
            PaperButton(title: Words.leave, prominent: false) {
                model.press { app.showLevels() }
            }
        }
    }

    /// The level's end line, the next level if there is one, and the list.
    private var endCard: some View {
        PaperCard(wall: Paper.wall(for: model.level)) {
            Text(Words.endCard(model.level))
                .font(.title3.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
                .allowsHitTesting(false)
            if AppModel.nextLevel(after: model.level) != nil {
                PaperButton(title: Words.next, prominent: true) {
                    model.press { app.playNext(after: model) }
                }
            } else {
                PaperButton(title: Words.wander(model.level), prominent: true) {
                    model.press { app.wander(after: model) }
                }
            }
            if model.guided {
                PaperButton(title: Words.withoutGuide, prominent: false) {
                    model.press { app.playAgainWithoutGuide(after: model) }
                }
            }
            PaperButton(title: Words.levels, prominent: false) {
                model.press { app.showLevels() }
            }
        }
    }
}
#endif

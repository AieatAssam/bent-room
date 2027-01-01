import BentAR
import BentLevels

/// Every string the game shows, in one place. Plain English, as few words as the job allows.
public enum Words {
    // MARK: Notices over the live camera

    public static let slowDown = "Slow down"
    public static let outsidePlayArea = "Step back into your clear space"
    /// Shown in place of a notice while the rooms fade near the edge, so the fade has a reason.
    public static let edgeOfSpace = "Edge of your clear space"
    /// The camera has passed a wall, pillar or shut door. The same words cover all three.
    public static let noWayThrough = "No way through there. Follow the arrow back."
    /// Shown when the position jumped, or came back far from where it was trusted. The player must confirm the grid.
    public static let checkSpace = "The grid may have moved. Does it still match your floor?"
    /// Shown before the level starts, in place of the wall notice, because the walls are not yet known.
    public static let stepIntoGrid = "Step into a square of the grid"
    /// Shown on the first run, before the first game, as its own paragraph above the safety line.
    public static let firstRunIntro = "You play by walking. The screen is your window into the rooms."
    /// Shown on the first run, before the first game, as its own paragraph.
    public static let firstRun = "Stop if you feel dizzy. Do not play near stairs, roads or water."

    public static func notice(_ notice: SafetyNotice) -> String {
        switch notice {
        case .slowDown: slowDown
        case .trackingLost(let loss): tracking(loss)
        case .outsidePlayArea: outsidePlayArea
        case .returnToCell: noWayThrough
        case .checkSpace: checkSpace
        }
    }

    /// What the player can do about lost tracking, by its reason.
    public static func tracking(_ loss: TrackingLoss) -> String {
        switch loss {
        case .tooPlain: "Too dark or too plain here. Point at ground with some detail."
        case .tooFast: "Move the device more slowly."
        case .starting: "Look around slowly."
        // ARKit looks for the place it knew, which is where the square was placed.
        case .relocalising: "Point the camera back at where your square was."
        case .limited, .unavailable: "Stand still and look around slowly."
        }
    }

    // MARK: Objectives, actions and messages

    public static let putDownLantern = "Put down the lantern"
    public static let findLantern = "Leave it here. Go through a door without a railing and find it again."
    public static let pickUpKey = "Pick up the orange key"
    public static let openLock = "Try it in the lock"
    public static let passMirror = "The key is backwards. Go through the door where the floor sign is reversed."
    public static let retryLock = "Now try the lock"
    public static let ringedPillar = "This room is home. Walk round the ringed pillar until you're back."
    public static let findBeacon = "Find the orange beacon"
    public static let returnHome = "Beacon found. Follow your thread home, or find a shorter way."
    public static let fourTurnsNotHome = "Four doors, and you're not home. Keep going."
    public static let fiveDoorsHome = "Five doors, and you're home."
    public static let differentPillar = "Different pillar. Counting again."

    /// The objective in words. Nil when the level is free wandering.
    public static func objective(_ objective: Objective) -> String? {
        switch objective {
        case .putDownLantern: putDownLantern
        case .findLantern: findLantern
        case .pickUpKey: pickUpKey
        case .openLock: openLock
        case .passMirror: passMirror
        case .retryLock: retryLock
        case .circlePillar(let doors):
            doors == 0 ? ringedPillar : "Round the pillar: \(doors) \(doors == 1 ? "door" : "doors")"
        case .findBeacon: findBeacon
        case .returnHome: returnHome
        case .wander: nil
        }
    }

    /// The message in words. Nil when the end card already says it.
    public static func message(_ message: GameMessage) -> String? {
        switch message {
        case .fourTurnsNotHome: fourTurnsNotHome
        case .fiveDoorsHome: fiveDoorsHome
        case .differentPillar: differentPillar
        case .levelComplete: nil
        }
    }

    /// The verb on the one button, for the objective the player can act on now.
    public static func verb(_ objective: Objective) -> String? {
        switch objective {
        case .putDownLantern: "Put down lantern"
        case .pickUpKey: "Pick up key"
        case .openLock, .passMirror, .retryLock: "Try key"
        default: nil
        }
    }

    /// The hint button: the compass arrow on, or off.
    public static let showWay = "Show way"
    public static let hideWay = "Hide way"
    /// Shown over the rooms until the player has held the screen once.
    public static let peekHint = "Hold the screen to see your real room"
    /// Shown for a few seconds when Loop first shows: the figure ahead is the player.
    public static let fromBehind = "That's you, from behind."

    /// The passing line's words. See `PassingLine`.
    public static func passingLine(_ line: PassingLine.Line) -> String {
        switch line {
        case .fromBehind: fromBehind
        case .holdToPeek: peekHint
        case .wander: wanderLine
        }
    }
    public static let building = "Building the rooms…"
    public static let leave = "Leave"
    /// On the card that asks before a level with progress is left. Plain: the level starts again.
    public static let leaveQuestion = "Leave this level? You'll lose your place."
    public static let keepPlaying = "Keep playing"
    public static let levels = "Levels"
    public static let wanderGroup = "Wander"
    /// The button that wanders one level: "Wander Bent" on its end card. VoiceOver reads the same words on the level list.
    public static func wander(_ level: LevelKind) -> String {
        "\(wanderGroup) \(levelName(level))"
    }
    public static let wanderLine = "Nothing to find, just rooms to walk."
    public static let next = "Next level"
    public static let openSettings = "Open Settings"
    public static let firstRunOK = "OK"
    public static let gameName = "Bent Room"
    public static let wayBack = "Way back"
    public static let wayToGo = "Way to go"
    /// VoiceOver's name for the held key, which Metal draws in a tile the screen reader cannot see.
    public static let keyInHand = "Key in your hand"
    public static let finished = "Finished"
    /// The camera stopped after it had started. The way back is the list.
    public static let cameraFailed = "The camera stopped. Go back to the list and try again."

    // MARK: Levels

    public static func levelName(_ level: LevelKind) -> String {
        switch level {
        case .loop: "Loop"
        case .flip: "Flip"
        case .bent: "Bent"
        }
    }

    /// One line saying what is strange about the level, shown before it starts.
    public static func levelLine(_ level: LevelKind) -> String {
        switch level {
        case .loop: "Walk straight on and you come back."
        case .flip: "A door that mirrors the room."
        case .bent: "A house where walking round a pillar doesn't bring you home."
        }
    }

    /// Where a way arrow points, for VoiceOver. `radians` is clockwise from straight ahead. Each direction
    /// takes the 90 degrees centred on it, so the word changes at 45 degrees either side of each direction.
    public static func direction(radians: Double) -> String {
        let turn = 2 * Double.pi
        var angle = radians.truncatingRemainder(dividingBy: turn)
        if angle < 0 {
            angle += turn
        }
        // Quarter turns from ahead, each quadrant starting 45 degrees before its direction.
        let quadrant = Int(((angle + Double.pi / 4) / (Double.pi / 2)).rounded(.down)) % 4
        return ["ahead", "right", "behind", "left"][quadrant]
    }

    /// The line on the end card, once the level is complete.
    public static func endCard(_ level: LevelKind) -> String {
        switch level {
        case .loop: "You walked straight on and came back to where you began."
        case .flip: "It fits. The door mirrored the room, but not the key in your hand."
        case .bent: "Home again. You can now wander all three levels."
        }
    }

    public static let mirrorHandsName = "Mirror Hands"
    public static let mirrorHandsLine = "Your camera, mirrored. Have pen and paper ready."
    public static let mirrorHandsStill = "Stand still. Write your name on paper, watching only the screen."
    public static let mirrorHandsRestored = "You moved, so the mirror stopped."
    public static let mirrorHandsLostTracking = "Tracking was lost, so the mirror stopped."
    public static let mirrorAgain = "Mirror again"

    // MARK: Setup

    /// Where to stand, for a clear space at least `side` metres square.
    public static func standAtCorner(needing side: Double) -> String {
        "Stand at a corner of a clear space, at least \(decimal(side)) by \(decimal(side)) m."
    }
    public static let atCorner = "I'm at a corner"
    public static let done = "I'm at the third corner"
    public static let walkTwoSides = "Walk to the next corner, then on to the one after."
    public static let walkNotUnderstood = "That wasn't two full sides. Start again."
    public static let lostTrackInWalk = "Tracking was lost. Start again."
    public static let confirmQuestion = "Look round the grid on the floor. Is it clear of steps, furniture, pets and children?"
    public static let itsClear = "It's clear"
    public static let measureAgainButton = "Measure again"
    /// The same button, where measuring again would throw away the progress made in the level.
    public static let measureAgainAndRestart = "Measure again and restart"
    /// On the check-space question: the grid still matches the floor, so the walk goes on.
    public static let itMatches = "It matches"

    /// Shown over the grid question when no floor plane has been found yet.
    public static let pointAtFloor = "Point the camera at the floor."

    /// The length of each side walked so far, to one decimal place in metres, shown large under the
    /// instruction: "2.4 m, then 1.1 m". Nil before any side is a metre long.
    public static func walkedSides(_ sides: [Double]) -> String? {
        sides.isEmpty ? nil : sides.map { "\(decimal($0)) m" }.joined(separator: ", then ")
    }

    /// A space too small for the requested level: its size and the size the level needs. The measured size
    /// is rounded down, so it never reads as the size needed. `levelsFit` adds the line before the level buttons.
    public static func tooSmall(width: Double, depth: Double, needed: Double, levelsFit: Bool) -> String {
        let text = "This space is \(decimal(width, roundingDown: true)) by \(decimal(depth, roundingDown: true)) m."
            + " You need \(decimal(needed)) by \(decimal(needed)) m."
        return levelsFit ? text + "\nThese levels fit:" : text
    }

    /// The camera permission was refused.
    public static let cameraDenied = "Camera access is off. Turn it on in Settings to play."
    /// This device cannot track its position.
    public static let unsupportedDevice = "Bent Room doesn't work on this device."

    /// A length in metres to one decimal place, with no Foundation. Rounded down on request, so a
    /// measured size never rounds up past the size it is compared with.
    static func decimal(_ metres: Double, roundingDown: Bool = false) -> String {
        // The small margin keeps 2.7 (held as 2.6999...) from rounding down to 2.6.
        let tenths = roundingDown ? Int((metres * 10 + 1e-9).rounded(.down)) : Int((metres * 10).rounded())
        return "\(tenths / 10).\(tenths % 10)"
    }
}

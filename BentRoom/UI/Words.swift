import BentAR
import BentLevels

/// Every string the game shows, in one place. Plain English, as few words as the job allows.
public enum Words {
    // MARK: Notices over the live camera

    public static let slowDown = "Slow down"
    public static let outsidePlayArea = "Step back into your square"
    /// Shown in place of a notice while the rooms fade near the edge, so the fade has a reason.
    /// It gives no direction: it also shows to a player who is stepping in, and a pillar stands in the middle of
    /// the smaller levels.
    public static let edgeOfSpace = "Edge of your square"
    /// The camera has passed a wall, pillar or shut door. The same words cover all three.
    public static let noWayThrough = "No way through there. Follow the arrow back."
    /// Shown when the position jumped, or came back far from where it was trusted. The player must confirm the square.
    public static let checkSpace = "The square may have moved. Is it still on clear ground?"
    /// Shown before the level starts, in place of the wall notice, because the walls are not yet known.
    public static let stepIntoGrid = "Stand in the middle of one of the small squares"
    /// Shown on the first run, before the first game, as its own paragraph.
    public static let firstRun = "Stop if you feel dizzy. Do not play near stairs, roads or water."

    // MARK: How to play

    /// The four cards of the tour, in order. See `TourCard`.
    public static let tourWalking = "You play by walking. The screen is your window into the rooms."
    public static let tourSquare = "Place the blue square on clear, flat ground. You play inside it."
    public static let tourEdge = "Hold a finger on the screen to see the real world. When the rooms fade, you're at the edge: stop."
    public static let tourNote = "The note at the top says what to do next. Its arrow points the way."
    public static let tourNext = "Next"
    public static let tourChooseLevel = "Choose a level"
    public static let tourSkip = "Skip"
    /// VoiceOver's reading of the dots under a card, for card `number` of `total`.
    public static func cardPosition(_ number: Int, of total: Int) -> String {
        "\(number) of \(total)"
    }
    /// The button on the level list that replays the tour.
    public static let howToPlay = "How to play"
    /// The switch on the level list that turns the arrows on and off, and its line under it.
    public static let guideName = "Guide"
    public static let guideLine = "Arrows point to what comes next."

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
    public static let peekHint = "Hold the screen to see the real world"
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

    /// Shown while the level's square follows the player.
    public static let aimSquare = "Turn until the square sits on clear, flat ground."
    public static let smaller = "Smaller"
    public static let larger = "Larger"
    /// VoiceOver's names for the two size buttons, which do not show what they change.
    public static let smallerSquare = "Smaller square"
    public static let largerSquare = "Larger square"
    public static let placeIt = "Place it here"
    /// Shown once the square is fixed to the ground.
    public static let confirmQuestion = "Walk round it if you need to. Is it clear of steps, furniture, roads, pets and children?"
    public static let itsClear = "It's clear"
    public static let moveIt = "Move it"
    /// Shown when a jump in tracking took the square off the ground it was placed on.
    public static let trackingJumped = "Tracking jumped. Place the square again."
    /// Leaves the level to place the square again.
    public static let placeAgain = "Place again"
    /// The same button, where placing again would throw away the progress made in the level.
    public static let placeAgainAndRestart = "Place again and restart"
    /// On the check-space question: the square is still on clear ground, so the walk goes on.
    public static let itsFine = "It's fine"

    /// The camera permission was refused.
    public static let cameraDenied = "Camera access is off. Turn it on in Settings to play."
    /// This device cannot track its position.
    public static let unsupportedDevice = "Bent Room doesn't work on this device."

    /// A length to one decimal place, with no Foundation: "2.7 m".
    public static func metres(_ length: Double) -> String {
        let tenths = Int((length * 10).rounded())
        return "\(tenths / 10).\(tenths % 10) m"
    }
}

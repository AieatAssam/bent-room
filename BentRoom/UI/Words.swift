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
    public static let edgeOfSpace = "The edge of your square is here"
    /// The camera has passed a wall, pillar or shut door. The same words cover all three.
    public static let noWayThrough = "No way through there. Follow the arrow back."
    /// Shown when the position jumped, or came back far from where it was trusted. The player must confirm the square.
    public static let checkSpace = "The blue square may have moved. Look down at it: is it still on clear ground?"
    /// Shown before the level starts, in place of the wall notice, because the walls are not yet known.
    public static let stepIntoGrid = "Walk into the middle of a small blue square. The game starts there."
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
        case .tooPlain: "The camera can't see enough here. Point it at brighter ground, or ground with a pattern."
        case .tooFast: "Too fast for the camera. Move more slowly."
        case .starting: "The camera is finding its place. Look around slowly."
        // ARKit looks for the place it knew, which is where the square was placed.
        case .relocalising: "The camera lost its place. Point it at the ground where your square was."
        case .limited, .unavailable: "The camera lost its place. Stand still and look around slowly."
        }
    }

    // MARK: Objectives, actions and messages

    public static let putDownLantern = "You're holding a lantern. Put it down here."
    public static let leaveLantern = "Leave the lantern there. Walk through an open doorway, one without bars."
    public static let lanternAgain = "There's your lantern again. Walk up to it."
    public static let pickUpKey = "Walk up to the orange key on its stand."
    public static let openLock = "Take the key to the lock: the stand with a key shape cut in it."
    public static let passMirror =
        "It doesn't fit: the key is back to front. Find the doorway where the floor letter is back to front too, and walk through."
    public static let retryLock = "The room has flipped. Try the key in the lock again."
    public static let ringedPillar =
        "This room is home. Walk round the pillar with the white ring, doorway by doorway, until you're home again."
    public static let findBeacon = "Find the tall orange beacon, three doorways from home."
    public static let returnHome = "You found it. Follow the thread on the floor home, or find a shorter way."
    public static let fourTurnsNotHome = "Four turns round a pillar, and this still isn't home."
    public static let fiveDoorsHome = "Five doorways round one pillar, and you're home."
    public static let differentPillar = "That was a different pillar, so the count starts again."

    /// The objective in words. `next` is what the player should reach now: the lantern is first walked away from,
    /// then walked up to. Nil when the level is free wandering.
    public static func objective(_ objective: Objective, next: GuideTarget? = nil) -> String? {
        switch objective {
        case .putDownLantern: putDownLantern
        case .findLantern:
            if case .object = next { lanternAgain } else { leaveLantern }
        case .pickUpKey: pickUpKey
        case .openLock: openLock
        case .passMirror: passMirror
        case .retryLock: retryLock
        case .circlePillar(let doors):
            doors == 0 ? ringedPillar
                : "\(doors) \(doors == 1 ? "doorway" : "doorways") so far. Keep going round the same pillar."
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
    public static let peekHint = "Touch and hold the screen to see the real world"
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
    public static let wanderLine = "Walk the rooms freely. There is nothing to find."
    public static let next = "Next level"
    public static let openSettings = "Open Settings"
    public static let firstRunOK = "OK"
    public static let gameName = "Bent Room"
    /// On the end card of a level that began with the guide on.
    public static let withoutGuide = "Play again without the guide"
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
        case .flip: "One door turns the whole room back to front."
        case .bent: "Walk round a pillar and you're not back where you began."
        }
    }

    /// Where a way arrow points, under the arrow and for VoiceOver. `radians` is clockwise from straight ahead.
    /// Each of the eight directions takes the 45 degrees centred on it.
    public static func direction(radians: Double) -> String {
        let eighth = Double.pi / 4
        let index = Int((radians / eighth).rounded())
        return ["ahead", "ahead right", "right", "behind right", "behind", "behind left", "left", "ahead left"][((index % 8) + 8) % 8]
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
    public static let mirrorHandsLine = "Write your name while you see your hands mirrored. You need pen and paper."
    public static let mirrorHandsStill = "Hold the device over your paper, keep it still, and write your name. Watch only the screen."
    public static let mirrorHandsRestored = "The mirror works only while the device stays still."
    public static let mirrorHandsLostTracking = "The camera lost its place, so the mirror stopped."
    public static let mirrorAgain = "Mirror again"

    // MARK: Setup

    /// Shown while the level's square follows the player.
    public static let aimSquare = "Point at the ground in front of you, and turn until the blue square lies on clear, flat ground."
    public static let smaller = "Smaller"
    public static let larger = "Larger"
    /// VoiceOver's names for the two size buttons, which do not show what they change.
    public static let smallerSquare = "Smaller square"
    public static let largerSquare = "Larger square"
    public static let placeIt = "Place it here"
    /// Shown once the square is fixed to the ground.
    public static let confirmQuestion = "You will walk about inside the blue square. Is all of it clear of steps, furniture, roads, pets and children?"
    public static let itsClear = "It's clear"
    public static let moveIt = "Move it"
    /// Shown when a jump in tracking took the square off the ground it was placed on.
    public static let trackingJumped = "The square slipped out of place. Place it again."
    /// Leaves the level to place the square again.
    public static let placeAgain = "Place again"
    /// The same button, where placing again would throw away the progress made in the level.
    public static let placeAgainAndRestart = "Place again and restart"
    /// On the check-space question: the square is still on clear ground, so the walk goes on.
    public static let itsFine = "Yes, it's clear"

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

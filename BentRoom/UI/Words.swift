import BentAR
import BentLevels

/// Every string the game shows, in one place. Plain English, as few words as the job allows.
public enum Words {
    // MARK: Notices over the live camera

    public static let slowDown = "Slow down"
    public static let trackingLost = "Tracking lost. Hold still."
    public static let outsidePlayArea = "Step back into the play area"
    public static let wallsAreNotReal = "Walls aren't real. Go back."
    /// Shown before the level starts, in place of "Walls aren't real", because the walls are not yet known.
    public static let stepIntoGrid = "Step into a square of the grid"
    /// Shown on the first run, before the first game.
    public static let firstRun = "Stop if you feel dizzy. Do not play near stairs, roads or water."

    public static func notice(_ notice: SafetyNotice) -> String {
        switch notice {
        case .slowDown: slowDown
        case .trackingLost: trackingLost
        case .outsidePlayArea: outsidePlayArea
        case .returnToCell: wallsAreNotReal
        }
    }

    // MARK: Objectives, actions and messages

    public static let putDownLantern = "Put down the lantern"
    public static let findLantern = "Walk away from it in a straight line until you find it"
    public static let pickUpKey = "Pick up the key"
    public static let openLock = "Try the key in the lock"
    public static let findBeacon = "Find the beacon"
    public static let returnHome = "Go back to the room you started in"
    public static let keyDoesNotFit = "The key is a mirror image. It doesn't fit."
    public static let fourTurnsNotHome = "Four turns, and you're not home."

    /// The objective in words. Nil when the level is free wandering.
    public static func objective(_ objective: Objective) -> String? {
        switch objective {
        case .putDownLantern: putDownLantern
        case .findLantern: findLantern
        case .pickUpKey: pickUpKey
        case .openLock: openLock
        case .circlePillar(let doors):
            doors == 0 ? "Walk round one pillar" : "Walk round one pillar. Doors so far: \(doors)"
        case .findBeacon: findBeacon
        case .returnHome: returnHome
        case .wander: nil
        }
    }

    /// The message in words. Nil when the end card already says it.
    public static func message(_ message: GameMessage) -> String? {
        switch message {
        case .keyDoesNotFit: keyDoesNotFit
        case .fourTurnsNotHome: fourTurnsNotHome
        case .levelComplete: nil
        }
    }

    /// The verb on the one button, for the objective the player can act on now.
    public static func verb(_ objective: Objective) -> String? {
        switch objective {
        case .putDownLantern: "Put down"
        case .pickUpKey: "Pick up"
        case .openLock: "Try key"
        default: nil
        }
    }

    public static let hint = "Hint"
    /// Shown for the first few seconds of play, until the player has held the screen once.
    public static let peekHint = "Touch and hold to see the real room"
    public static let building = "Building the rooms…"
    public static let leave = "Leave"
    public static let levels = "Levels"
    public static let wandering = "Wandering is open. Walk where you like, with nothing to find."
    public static let wanderGroup = "Wander"
    public static let wanderLine = "Nothing to find, just rooms to walk."
    public static let next = "Next level"
    public static let openSettings = "Open Settings"
    public static let firstRunOK = "OK"
    public static let gameName = "Bent Room"
    public static let wayBack = "Way back"
    public static let wayHome = "Way home"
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
        case .loop: "A room that loops."
        case .flip: "A door that mirrors you."
        case .bent: "A house where four right turns don't bring you home."
        }
    }

    /// The line on the end card, once the level is complete.
    public static func endCard(_ level: LevelKind) -> String {
        switch level {
        case .loop: "You walked away and found it again, in a room you had left."
        case .flip: "The key turns. The room had been mirrored all along."
        case .bent: "Home again, with the beacon found."
        }
    }

    public static let mirrorHandsName = "Mirror Hands"
    public static let mirrorHandsLine = "The live camera, flipped."
    public static let mirrorHandsStill = "Stand still and try to write your name."
    public static let mirrorHandsRestored = "The view is normal again, because it only works while you stand still."
    public static let mirrorAgain = "Mirror again"

    // MARK: Setup

    public static let standAtCorner = "Stand at a corner of your clear space, holding the phone upright."
    public static let atCorner = "I'm at a corner"
    public static let done = "Done"
    /// Shown in place of the instruction while ARKit cannot yet track the phone.
    public static let holdUp = "Hold the phone up and look around"
    public static let walkTwoSides = "Walk along two full sides"
    public static let walkNotUnderstood = "That walk did not make two full sides. Walk along two full sides."
    public static let lostTrackInWalk = "Tracking was lost during the walk. Start again from a corner."
    public static let confirmQuestion = "Is the grid clear of steps, furniture, pets and children?"
    public static let itsClear = "It's clear"
    public static let measureAgainButton = "Measure again"
    public static let noLevelFits = "No level fits this space. Find a bigger clear space."

    /// The walk so far, with its length to one decimal place in metres.
    public static func walking(metres: Double) -> String {
        "\(walkTwoSides). \(decimal(metres)) m so far"
    }

    /// A space too small for the requested level: its size and the size the level needs.
    public static func tooSmall(width: Double, depth: Double, needed: Double) -> String {
        "The space is \(decimal(width)) by \(decimal(depth)) m. This level needs \(decimal(needed)) m square."
    }

    /// The levels that fit a space, by name.
    public static func levelsThatFit(_ levels: [LevelKind]) -> String {
        "Levels that fit: " + levels.map(levelName).joined(separator: ", ")
    }

    /// The camera permission was refused.
    public static let cameraDenied = "Camera access is off. Turn it on in Settings to play."
    /// This device cannot track its position.
    public static let unsupportedDevice = "This phone can't track its position, so it can't play."

    /// A length in metres to one decimal place, with no Foundation.
    static func decimal(_ metres: Double) -> String {
        let tenths = Int((metres * 10).rounded())
        return "\(tenths / 10).\(tenths % 10)"
    }
}

import BentAR
import BentRender
import BentWorld

/// What the player does with one tap. The UI maps touches to these; the level decides what they mean.
public enum PlayerAction: Sendable {
    /// The one tap: put something down, pick something up, or try a lock.
    case primary
    /// Shows the way, or hides it.
    case toggleHint
}

/// What the player is currently trying to do. The UI turns this into words.
public enum Objective: Hashable, Sendable {
    /// Level 1: put the lantern down where the player stands.
    case putDownLantern
    /// Level 1: walk away, then find the lantern again from another cell.
    case findLantern
    /// Level 2: pick up the key from its place in the room.
    case pickUpKey
    /// Level 2: try the key in the lock.
    case openLock
    /// Level 2: the key was tried and refused, and the player is still on the side it was picked up on.
    /// The way on is through the door where the floor sign is reversed.
    case passMirror
    /// Level 2: the key was tried and refused, and the player has gone through that door. Try it again.
    case retryLock
    /// Level 3, part A: walk round one pillar. `doors` counts the doors walked in this circuit.
    case circlePillar(doors: Int)
    /// Level 3, part B: find the beacon three doorways from home.
    case findBeacon
    /// Level 3, part B: walk back to home, the room the pillar circuit began in.
    case returnHome
    /// Free wandering, and the state after a level is complete.
    case wander
}

/// A message for the screen. The UI owns the words.
public enum GameMessage: Hashable, Sendable {
    /// Level 3: four doors round the pillar, and the player is not home.
    case fourTurnsNotHome
    /// Level 3: the fifth door brought the player home, so the circuit closes.
    case fiveDoorsHome
    /// Level 3: a door that is not the next turn round the pillar, after two or more doors were counted.
    case differentPillar
    case levelComplete
}

/// A sound to start. The audio layer owns the sounds.
public enum SoundCue: Hashable, Sendable {
    case footstep
    /// A doorway was crossed. `crossings` counts every crossing in the session, so the door tone can shift with each one.
    case door(crossings: Int)
    /// The player came up to a pillar.
    case pillar
    case pickUp, putDown, refuse, success
}

/// Everything the UI and renderer need after one camera sample.
public struct GameFrame: Sendable {
    /// What the safety monitor decided: how much live camera to show, and any notice.
    public var safety: SafetyOutput
    public var objective: Objective
    /// A message to show, or nil. It stays up for `GameSession.messageDuration` seconds.
    public var message: GameMessage?
    /// Everything to draw inside rooms: the player's figure, and the level's objects.
    public var props: [Prop]
    /// The item shown in the player's hand, if any.
    public var heldItem: MeshKey?
    /// What the player should reach next, whether or not the way is shown. Nil when there is nowhere to go.
    public var guide: GuideTarget?
    /// A unit vector in play-area coordinates towards `guide`. Nil when the way is not shown.
    public var compass: Vec2?
    /// Whether the button that shows the way is offered now.
    public var hintAvailable: Bool
    /// Whether the way is shown. Only meaningful when `hintAvailable` is true.
    public var hintOn: Bool
    /// Whether the primary action would do something right now.
    public var canAct: Bool
    /// Cues that start on this frame.
    public var sounds: [SoundCue]
    /// Whether the level is complete.
    public var completed: Bool
}

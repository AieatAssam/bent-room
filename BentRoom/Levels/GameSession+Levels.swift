import BentRender
import BentWorld

/// The rules of each level: what the primary action does, when each objective is complete, and
/// what a doorway means in level 3.
extension GameSession {
    /// The key's resting place, in plan coordinates as a fraction of the room's side. It sits off
    /// centre, so the player has to walk to it, and beyond reach from the start cell's centre.
    static let keyPlan = Vec2(0.30, -0.30)
    /// The lock's place on the floor, in the same units. It is on the other side of the room from the
    /// key, so the two are never met on the same walk.
    static let lockPlan = Vec2(-0.3, 0.3)
    /// How high the key rests, in metres: about waist height, so it is seen from standing and reached without stooping.
    static let keyHeight = 1.0
    /// The beacon's place in the room, in the same units. It stands off the centre lines along which
    /// the walks between doorways run, so the player walks past it rather than into it.
    static let beaconPlan = Vec2(0.28, 0.28)
    /// How far inside the room a chalk mark lies, in metres: clear of the doorway frame, so the mark reads as inside the room.
    static let chalkInset = 0.25

    /// The key's place in the room, in plan coordinates.
    var keyPosition: Vec2 { GameSession.keyPlan * area.cellSize }
    /// The lock's place in the room, in plan coordinates.
    var lockPosition: Vec2 { GameSession.lockPlan * area.cellSize }
    /// The beacon's place in the room, in plan coordinates.
    var beaconPosition: Vec2 { GameSession.beaconPlan * area.cellSize }

    /// Whether the player is in one of the levels' three-part objectives, where the hint works.
    var isBentPart: Bool {
        switch objective {
        case .circlePillar, .findBeacon, .returnHome:
            return true
        default:
            return false
        }
    }

    /// Whether the thread is being laid: level 3 story, while the player walks its two parts.
    var threadActive: Bool {
        mode == .story && level == .bent && !completed
    }

    /// Whether the primary action would do something in this state.
    func primaryWouldAct(in state: PlayerState) -> Bool {
        let here = roomPosition(in: state)
        switch objective {
        case .putDownLantern:
            return true
        case .pickUpKey:
            return (here - keyPosition).length < GameSession.reach
        case .openLock:
            return (here - lockPosition).length < GameSession.reach
        default:
            return false
        }
    }

    /// Applies one tap.
    mutating func perform(_ action: PlayerAction, sounds: inout [SoundCue]) {
        switch action {
        case .toggleHint:
            if isBentPart {
                hintOn.toggle()
            }
        case .primary:
            guard let state, primaryWouldAct(in: state) else { return }
            switch objective {
            case .putDownLantern:
                lantern = Lantern(position: roomPosition(in: state), cell: state.cell)
                sounds.append(.putDown)
                objective = .findLantern
            case .pickUpKey:
                mirroredAtPickUp = state.mirrored
                sounds.append(.pickUp)
                objective = .openLock
            case .openLock:
                // The room, lock included, is mirrored relative to the key only if the player has
                // come through a mirroring door since picking the key up.
                if state.mirrored != mirroredAtPickUp {
                    complete(sounds: &sounds)
                } else {
                    sounds.append(.refuse)
                    shownMessage = ShownMessage(message: .keyDoesNotFit, time: clock)
                }
            default:
                break
            }
        }
    }

    /// Checks the objectives that depend on where the player is, not on a tap.
    mutating func advanceObjective(sounds: inout [SoundCue]) {
        guard let state, let here = playerInRoom else { return }
        switch objective {
        case .findLantern:
            // Finding it again means reaching it from another cell, so walking back in the same cell does not count.
            if let lantern, lantern.cell != state.cell, (here - lantern.position).length < GameSession.reach {
                complete(sounds: &sounds)
            }
        case .findBeacon:
            if state.room == beaconRoom {
                sounds.append(.pickUp)
                objective = .returnHome
            }
        case .returnHome:
            if state.room == graph.start {
                complete(sounds: &sounds)
            }
        default:
            break
        }
    }

    /// Marks the level complete, and moves on to free wandering.
    mutating func complete(sounds: inout [SoundCue]) {
        completed = true
        objective = .wander
        sounds.append(.success)
        shownMessage = ShownMessage(message: .levelComplete, time: clock)
    }

    /// Level 3 part A: counts the doors round the pillar and lays chalk. Part B starts when the
    /// circuit returns to its home room after five doors.
    mutating func doorwayCrossed(from previous: PlayerState, through edge: Edge, sounds: inout [SoundCue]) {
        guard let state else { return }
        let layout = area.layout
        // The doorway as seen from the room just left, and from the room just entered.
        let leaving = previous.pose.inverse.apply(edge)
        let arriving = state.pose.inverse.apply(edge.opposite)
        if threadActive {
            thread.cross(ThreadTrail.Doorway(from: previous.cell, to: state.cell), into: state.room,
                         leaving: layout.doorwayCentre(leaving), arriving: layout.doorwayCentre(arriving))
        }

        guard case .circlePillar = objective else { return }
        if circuit.cross(edge, leaving: previous.room) {
            chalk.removeAll()
        }
        let doors = circuit.doors
        let inside = arriving.direction * (layout.halfRoom - GameSession.chalkInset)
        chalk.append(Prop(mesh: PropKeys.chalk(doors), room: state.room,
                          transform: floorTransform(at: inside, facing: arriving.opposite.direction)))
        if doors == 4, state.room != circuit.home {
            shownMessage = ShownMessage(message: .fourTurnsNotHome, time: clock)
        }
        objective = .circlePillar(doors: doors)
        closingCircuit = doors == 5 && state.room == circuit.home
    }

    /// Ends part A and starts part B: the beacon is chosen from where the player stands now.
    mutating func closeCircuit(sounds: inout [SoundCue]) {
        guard let state else { return }
        closingCircuit = false
        sounds.append(.success)
        beaconRoom = chooseBeaconRoom(from: state)
        objective = .findBeacon
    }

    /// The beacon: among the rooms three doorways from the start, the one fewest doors from the
    /// player's state now. Ties go to the lowest index.
    func chooseBeaconRoom(from state: PlayerState) -> RoomID {
        let doors = Reachability.fewestDoors(from: state, in: graph, grid: area.grid)
        let bent = GameSession.bentGraph
        let candidates = (0..<bent.roomCount).map(RoomID.init).filter { bent.distance(of: $0) == 3 }
        // Rooms three doorways from the start always exist (there are 28), so the minimum is always found.
        return candidates.min { a, b in
            (doors[a] ?? .max, a.index) < (doors[b] ?? .max, b.index)
        }!
    }

    /// The props of the current level: the lantern, the key and lock, the chalk, the beacon and the thread.
    func levelProps() -> [Prop] {
        switch level {
        case .loop:
            guard let lantern else { return [] }
            return [Prop(mesh: PropKeys.lantern, room: graph.start,
                         transform: floorTransform(at: lantern.position, facing: Vec2(1, 0)))]
        case .flip:
            var props = [Prop(mesh: PropKeys.lock, room: graph.start,
                              transform: floorTransform(at: lockPosition, facing: -lockPosition))]
            if mirroredAtPickUp == nil {
                let key = Mat4.translation(SIMD3(Float(keyPosition.x), Float(GameSession.keyHeight), Float(-keyPosition.y)))
                props.append(Prop(mesh: PropKeys.key, room: graph.start, transform: key))
            }
            return props
        case .bent:
            var props = chalk
            if let beaconRoom {
                props.append(Prop(mesh: PropKeys.beacon, room: beaconRoom,
                                  transform: floorTransform(at: beaconPosition, facing: Vec2(1, 0))))
            }
            props += thread.pieces.map { Prop(mesh: PropKeys.thread, room: $0.room, transform: $0.transform) }
            return props
        }
    }
}

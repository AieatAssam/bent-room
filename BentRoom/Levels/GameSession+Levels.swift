import BentRender
import BentWorld
import Foundation

/// The rules of each level: what the primary action does, when each objective is complete, and
/// what a doorway means in level 3.
extension GameSession {
    /// The key's resting place, in plan coordinates as a fraction of the room's side. It sits off
    /// centre, so the player has to walk to it.
    static let keyPlan = Vec2(0.20, -0.20)
    /// The lock's place on the floor, in the same units. It is on the other side of the room from the
    /// key, so the two are never met on the same walk.
    static let lockPlan = Vec2(-0.20, 0.20)
    /// How high the key rests, in metres: the top of its stand, about waist height, so it is seen from
    /// standing and reached without stooping.
    static let keyHeight = Double(KeyStandMesh.height)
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

    /// Whether the hint button is offered, and the hint works: level 3's pillar circuit, the search for
    /// the beacon and the walk home.
    var hintAvailable: Bool {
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
        switch objective {
        case .putDownLantern:
            return true
        case .pickUpKey:
            return isInReachAndView(keyPosition, in: state)
        case .openLock, .passMirror, .retryLock:
            return isInReachAndView(lockPosition, in: state)
        default:
            return false
        }
    }

    /// Whether the object at `point`, in room coordinates, is within `objectReach` of the player and its
    /// centre lies within `viewHalfAngle` of the way the phone faces, measured in plan view.
    func isInReachAndView(_ point: Vec2, in state: PlayerState) -> Bool {
        let towards = point - roomPosition(in: state)
        let distance = towards.length
        guard distance < GameSession.objectReach else { return false }
        guard distance > 0 else { return true }
        let facing = state.pose.inverse.apply(heading)
        return towards.dot(facing) >= distance * facing.length * cos(GameSession.viewHalfAngle)
    }

    /// The objective for the lock, once the player has tried it. Before any refusal it is plain. After one,
    /// the way on depends on whether the player has gone through the mirroring door since picking up the key.
    func lockObjective(in state: PlayerState) -> Objective {
        guard keyRefused else { return .openLock }
        return state.mirrored == mirroredAtPickUp ? .passMirror : .retryLock
    }

    /// Applies one tap.
    mutating func perform(_ action: PlayerAction, sounds: inout [SoundCue]) {
        switch action {
        case .toggleHint:
            if hintAvailable {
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
            case .openLock, .passMirror, .retryLock:
                // The room, lock included, is mirrored relative to the key only if the player has
                // come through a mirroring door since picking the key up.
                if state.mirrored != mirroredAtPickUp {
                    complete(sounds: &sounds)
                } else {
                    sounds.append(.refuse)
                    keyRefused = true
                    objective = lockObjective(in: state)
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
        case .openLock, .passMirror, .retryLock:
            if keyRefused {
                objective = lockObjective(in: state)
            }
        case .findBeacon:
            if state.room == beaconRoom {
                sounds.append(.pickUp)
                objective = .returnHome
            }
        case .returnHome:
            if state.room == homeRoom {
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

    /// Level 3 part A: counts the doors round the pillar and lays chalk. Part A closes when the circuit
    /// returns to its home room after five doors.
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
        let countedBefore = circuit.doors
        if circuit.cross(edge, leaving: previous.room) {
            chalk.removeAll()
            if countedBefore >= 2 {
                shownMessage = ShownMessage(message: .differentPillar, time: clock)
            }
        }
        let doors = circuit.doors
        let inside = arriving.direction * (layout.halfRoom - GameSession.chalkInset)
        chalk.append(Prop(mesh: PropKeys.chalk(doors), room: state.room,
                          transform: floorTransform(at: inside, facing: arriving.opposite.direction)))
        if doors == 4, state.room != circuit.home {
            shownMessage = ShownMessage(message: .fourTurnsNotHome, time: clock)
        }
        objective = .circlePillar(doors: doors)
        if doors == 5, state.room == circuit.home {
            closingCircuit = state.room
        }
    }

    /// Ends part A and starts part B. Home is the room the circuit began in. The beacon is chosen from
    /// where the player stands now, and the thread starts again from home.
    mutating func closeCircuit(home: RoomID, sounds: inout [SoundCue]) {
        guard let state else { return }
        closingCircuit = nil
        sounds.append(.success)
        homeRoom = home
        beaconRoom = chooseBeaconRoom(home: home, from: state)
        objective = .findBeacon
        shownMessage = ShownMessage(message: .fiveDoorsHome, time: clock)
        thread = ThreadTrail(room: home, at: roomPosition(in: state))
    }

    /// The beacon: a room `beaconDoorways` doorways from home, that the player can walk to and is not in.
    /// Of those, the one fewest doors from the player's state now. Ties go to the lowest index.
    func chooseBeaconRoom(home: RoomID, from state: PlayerState) -> RoomID {
        let doors = Reachability.fewestDoors(from: state, in: graph, grid: area.grid)
        let fromHome = graph.roomDistances(from: home)
        let candidates = fromHome.compactMap { room, distance -> RoomID? in
            distance == GameSession.beaconDoorways && doors[room] != nil && room != state.room ? room : nil
        }
        // Every open room has rooms three doorways away (see the bent level tests), so there is always a candidate.
        return candidates.min { a, b in
            (doors[a] ?? .max, a.index) < (doors[b] ?? .max, b.index)
        }!
    }

    /// The chalk rings for level 3: the pillar nearest the player when the level starts. One ring sits at
    /// that pillar's corner in each of the five rooms the circuit round it passes through, walked anticlockwise
    /// from the start room. Each room's corner is found through its own pose, so the rings are right for
    /// either direction of walk.
    func makePillarRings(from start: PlayerState) -> [Prop] {
        let size = area.cellSize
        let pillar = PillarRing.nearestInteriorPillar(to: position, grid: area.grid, cellSize: size)
        let quadrant = PillarRing.quadrant(of: pillar, in: start.cell, cellSize: size)
        var rings: [Prop] = []
        var state = start
        for edge in PillarRing.doors(quadrant: quadrant) {
            let corner = state.pose.inverse.apply(pillar - area.centre(of: state.cell))
            rings.append(Prop(mesh: PropKeys.pillarRing, room: state.room,
                              transform: floorTransform(at: corner, facing: Vec2(1, 0))))
            guard let next = state.crossing(edge, in: graph, grid: area.grid) else { break }
            state = next
        }
        return rings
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
                props.append(Prop(mesh: PropKeys.keyStand, room: graph.start,
                                  transform: floorTransform(at: keyPosition, facing: Vec2(1, 0))))
                let key = Mat4.translation(SIMD3(Float(keyPosition.x), Float(GameSession.keyHeight), Float(-keyPosition.y)))
                props.append(Prop(mesh: PropKeys.key, room: graph.start, transform: key))
            }
            return props
        case .bent:
            var props = pillarRings + chalk
            if let beaconRoom {
                props.append(Prop(mesh: PropKeys.beacon, room: beaconRoom,
                                  transform: floorTransform(at: beaconPosition, facing: Vec2(1, 0))))
            }
            props += thread.pieces.map { Prop(mesh: PropKeys.thread, room: $0.room, transform: $0.transform) }
            return props
        }
    }
}

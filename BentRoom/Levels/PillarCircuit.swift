import BentWorld

/// The doors walked round one pillar, for level 3 part A (brief, section 6).
///
/// A circuit continues while each door is a quarter turn from the one before, always the same way:
/// all anticlockwise, or all clockwise. Any other door starts a new circuit.
struct PillarCircuit: Sendable {
    /// The physical doors walked in this circuit, in order.
    private var edges: [Edge] = []
    /// The room the circuit began in.
    private(set) var home: RoomID?
    /// +1 for anticlockwise, -1 for clockwise. Nil until the second door fixes it.
    private var turn: Int?

    var doors: Int { edges.count }

    /// The door walked last in this circuit, in the frame of the cell it was walked from. Nil before the first door.
    var lastDoor: Edge? { edges.last }

    /// Records a door walked out of `room` through the physical `edge`. Returns true when the door
    /// starts a new circuit, so that the marks of the old one can be cleared.
    mutating func cross(_ edge: Edge, leaving room: RoomID) -> Bool {
        if let last = edges.last {
            if let turn {
                if edge == last.rotated(byQuarterTurns: turn) {
                    edges.append(edge)
                    return false
                }
            } else if edge == last.rotated(byQuarterTurns: 1) {
                turn = 1
                edges.append(edge)
                return false
            } else if edge == last.rotated(byQuarterTurns: -1) {
                turn = -1
                edges.append(edge)
                return false
            }
        }
        edges = [edge]
        home = room
        turn = nil
        return true
    }
}

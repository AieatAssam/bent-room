/// Breadth-first search over player states, where every door costs one step.
public enum Reachability {
    /// Every state reachable from `start` on `grid`, with the fewest doors needed to reach it.
    public static func states(from start: PlayerState,
                              in graph: some RoomGraph,
                              grid: PlayGrid) -> [PlayerState: Int] {
        var doors: [PlayerState: Int] = [start: 0]
        var frontier = [start]
        var depth = 0
        while !frontier.isEmpty {
            depth += 1
            var next: [PlayerState] = []
            for state in frontier {
                for edge in Edge.allCases {
                    guard let step = state.crossing(edge, in: graph, grid: grid),
                          doors[step] == nil else { continue }
                    doors[step] = depth
                    next.append(step)
                }
            }
            frontier = next
        }
        return doors
    }

    /// The fewest doors needed to reach each room, from `start`, on `grid`.
    public static func fewestDoors(from start: PlayerState,
                                   in graph: some RoomGraph,
                                   grid: PlayGrid) -> [RoomID: Int] {
        var rooms: [RoomID: Int] = [:]
        for (state, doors) in states(from: start, in: graph, grid: grid) {
            rooms[state.room] = min(rooms[state.room] ?? doors, doors)
        }
        return rooms
    }
}

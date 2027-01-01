import BentWorld

/// Shortest routes through doorways, searched over whole player states.
public enum RoutePlanner {
    /// The physical edges to walk, in order, from `start` to the first state that satisfies `goal`,
    /// using the fewest doors. Empty if `start` already satisfies it. Nil if no such state is reachable.
    public static func route(from start: PlayerState, in graph: some RoomGraph, grid: PlayGrid,
                             to goal: (PlayerState) -> Bool) -> [Edge]? {
        if goal(start) { return [] }
        var cameFrom: [PlayerState: (state: PlayerState, edge: Edge)] = [:]
        var visited: Set<PlayerState> = [start]
        var frontier = [start]
        while !frontier.isEmpty {
            var next: [PlayerState] = []
            for state in frontier {
                for edge in Edge.allCases {
                    guard let step = state.crossing(edge, in: graph, grid: grid), !visited.contains(step) else {
                        continue
                    }
                    visited.insert(step)
                    cameFrom[step] = (state, edge)
                    if goal(step) {
                        return edges(from: start, to: step, cameFrom: cameFrom)
                    }
                    next.append(step)
                }
            }
            frontier = next
        }
        return nil
    }

    /// Follows the search back from `end` to `start`, and returns the edges in walking order.
    private static func edges(from start: PlayerState, to end: PlayerState,
                              cameFrom: [PlayerState: (state: PlayerState, edge: Edge)]) -> [Edge] {
        var edges: [Edge] = []
        var current = end
        while current != start {
            // Every state reached by the search has a recorded way in, so the lookup cannot fail.
            let link = cameFrom[current]!
            edges.append(link.edge)
            current = link.state
        }
        return edges.reversed()
    }
}

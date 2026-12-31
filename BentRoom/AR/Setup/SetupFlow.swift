import BentWorld

/// The play-area setup: stand at a corner, walk the edge of the clear space, check the
/// grid shown on the live camera, and confirm the space is clear. The UI drives it and
/// feeds it plan positions. It holds no ARKit types.
public struct SetupFlow: Sendable {
    public enum State: Equatable, Sendable {
        /// Waiting for the player to stand at a corner of the clear space.
        case standAtCorner
        /// Walking the edge. `pathLength` is the metres walked so far.
        case walkingEdge(pathLength: Double)
        /// The walk does not fit the requested level. `available` lists the levels that do fit,
        /// and may be empty.
        case tooSmall(available: [LevelFit], measured: MeasuredSpace)
        /// The grid is drawn on the live camera. Waiting for the player to confirm there are
        /// no steps, furniture, pets or children in it.
        case confirmGrid(PlayArea, PlayFrame, level: LevelKind)
        /// The player has confirmed the space is clear, and the level can start.
        case ready(PlayArea, PlayFrame, level: LevelKind)
    }

    /// Positions closer than this to the previous one are dropped. ARKit reports a pose
    /// every frame, about 60 a second. At walking pace neighbouring poses are about 2 mm
    /// apart, so anything under 5 cm is jitter rather than walking. Our choice.
    static let minimumSampleSpacing = 0.05

    public private(set) var state: State = .standAtCorner
    private let requestedLevel: LevelKind
    /// The corner followed by the samples walked, in plan coordinates.
    private var path: [Vec2] = []
    private var pathLength = 0.0

    public init(level: LevelKind) {
        self.requestedLevel = level
    }

    /// Starts the walk at the corner where the player is standing. Only has an effect at `.standAtCorner`.
    public mutating func markCorner(at position: Vec2) {
        guard state == .standAtCorner else { return }
        path = [position]
        pathLength = 0
        state = .walkingEdge(pathLength: 0)
    }

    /// Records a position along the walk. Ignored unless the player is walking, and when
    /// it is too close to the last recorded position.
    public mutating func addSample(_ position: Vec2) {
        guard case .walkingEdge = state, let last = path.last else { return }
        let step = (position - last).length
        guard step >= SetupFlow.minimumSampleSpacing else { return }
        path.append(position)
        pathLength += step
        state = .walkingEdge(pathLength: pathLength)
    }

    /// Ends the walk and fits the space. If the walk does not make two sides, the setup
    /// starts again from the corner.
    public mutating func finishWalk() {
        guard case .walkingEdge = state else { return }
        guard let measured = SpaceFitter.fit(path: path) else {
            restart()
            return
        }
        if let shown = playArea(for: requestedLevel, in: measured) {
            state = .confirmGrid(shown.area, shown.frame, level: requestedLevel)
        } else {
            state = .tooSmall(available: fits(in: measured), measured: measured)
        }
    }

    /// Picks one of the levels that fit the measured space, and shows its grid.
    /// Ignored unless the state is `.tooSmall` and the level is one of the available ones.
    public mutating func choose(_ level: LevelKind) {
        guard case .tooSmall(let available, let measured) = state,
              available.contains(where: { $0.level == level }),
              let shown = playArea(for: level, in: measured) else { return }
        state = .confirmGrid(shown.area, shown.frame, level: level)
    }

    /// The player confirms there are no hazards in the grid. Only has an effect at `.confirmGrid`.
    public mutating func confirmClear() {
        guard case .confirmGrid(let area, let frame, let level) = state else { return }
        state = .ready(area, frame, level: level)
    }

    /// Clears the walk and returns to the corner.
    public mutating func restart() {
        path = []
        pathLength = 0
        state = .standAtCorner
    }
}

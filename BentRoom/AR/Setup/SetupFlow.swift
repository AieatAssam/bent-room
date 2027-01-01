import BentWorld

/// The play-area setup: stand at a corner, walk the edge of the clear space, check the
/// grid shown on the live camera, and confirm the space is clear. The UI drives it and
/// feeds it plan positions. It holds no ARKit types.
public struct SetupFlow: Sendable {
    public enum State: Equatable, Sendable {
        /// Waiting for the player to stand at a corner of the clear space.
        case standAtCorner
        /// Walking the edge. `sides` is the length of each straight side walked so far, in walking order.
        case walkingEdge(sides: [Double])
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
    /// The space the walk measured, once it has made two sides. Nil before that, and after a restart.
    public private(set) var measured: MeasuredSpace?
    private let requestedLevel: LevelKind
    /// The corner followed by the samples walked, in plan coordinates. Empty before the walk starts.
    public private(set) var path: [Vec2] = []

    public init(level: LevelKind) {
        self.requestedLevel = level
    }

    /// Starts with a space measured earlier in the same AR world, so the grid is shown without a walk.
    public init(level: LevelKind, kept space: MeasuredSpace) {
        requestedLevel = level
        show(space)
    }

    /// Starts the walk at the corner where the player is standing. Only has an effect at `.standAtCorner`.
    public mutating func markCorner(at position: Vec2) {
        guard state == .standAtCorner else { return }
        path = [position]
        state = .walkingEdge(sides: [])
    }

    /// Records a position along the walk. Ignored unless the player is walking, and when
    /// it is too close to the last recorded position.
    public mutating func addSample(_ position: Vec2) {
        guard case .walkingEdge = state, let last = path.last else { return }
        let step = (position - last).length
        guard step >= SetupFlow.minimumSampleSpacing else { return }
        path.append(position)
        state = .walkingEdge(sides: SpaceFitter.sideLengths(path: path))
    }

    /// Ends the walk and fits the space. If the walk does not make two sides, the setup
    /// starts again from the corner.
    public mutating func finishWalk() {
        guard case .walkingEdge = state else { return }
        guard let space = SpaceFitter.fit(path: path) else {
            restart()
            return
        }
        show(space)
    }

    /// Shows the grid for the requested level in `space`, or the levels that fit it when the level does not.
    private mutating func show(_ space: MeasuredSpace) {
        measured = space
        if let shown = playArea(for: requestedLevel, in: space) {
            state = .confirmGrid(shown.area, shown.frame, level: requestedLevel)
        } else {
            state = .tooSmall(available: fits(in: space), measured: space)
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

    /// Clears the walk and the measured space, and returns to the corner.
    public mutating func restart() {
        path = []
        measured = nil
        state = .standAtCorner
    }
}

/// The three levels and the grid each one is played on.
public enum LevelKind: Int, CaseIterable, Sendable {
    case loop = 1, flip, bent

    /// Cells along each side of the grid. Brief section 3: Loop and Flip use 2x2, and
    /// Bent must use 3x3 so that every room can be reached.
    public var gridSide: Int {
        switch self {
        case .loop, .flip: 2
        case .bent: 3
        }
    }

    /// The cell sizes the level can be played at, in metres. Brief section 3: 1.0 to 1.5 m
    /// for Loop and Flip, and 0.9 to 1.5 m for Bent.
    public var cellRange: ClosedRange<Double> {
        switch self {
        case .loop, .flip: 1.0...1.5
        case .bent: 0.9...1.5
        }
    }

    /// The cell size the square is first shown at, in metres: the smallest that shows the rooms clearly. Loop and
    /// Bent show them nearly in full at the smallest size the brief allows. Flip walks out towards the edges, and at
    /// its smallest the rooms are more than half faded for a tenth of the walk, so it opens larger. The player can
    /// make the square smaller. Our choice.
    public var startingCell: Double {
        switch self {
        case .loop: 1.0
        case .flip: 1.2
        case .bent: 0.9
        }
    }
}

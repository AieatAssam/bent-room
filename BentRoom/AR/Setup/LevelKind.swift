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
    /// The cell size the square is first shown at, in metres. At the smallest sizes the player is never far from
    /// an edge, so the rooms stay faint: at 1.0 m a corner room shows at a quarter of its strength, and at 1.2 m
    /// at half. Three cells of 1.0 m is the most that Bent can ask of an ordinary room. The player can make the
    /// square smaller. Our choice.
    public var startingCell: Double {
        switch self {
        case .loop, .flip: 1.2
        case .bent: 1.0
        }
    }
}

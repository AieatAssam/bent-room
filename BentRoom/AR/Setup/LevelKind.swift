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

    /// The smallest clear side the level can use: the grid side times the smallest cell.
    /// Brief section 7 gives 2 m for Loop and Flip, and 2.7 m for Bent.
    public var minimumClearSide: Double {
        Double(gridSide) * cellRange.lowerBound
    }
}

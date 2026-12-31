import BentWorld

/// A level that fits a measured space, and the largest cell size it can be played at there.
public struct LevelFit: Equatable, Sendable {
    public let level: LevelKind
    public let cellSize: Double

    public init(level: LevelKind, cellSize: Double) {
        self.level = level
        self.cellSize = cellSize
    }
}

/// Slack, in metres, when comparing a space with a level's minimum. 2.7 m divided by 3
/// is not exactly 0.9 in binary floating point, so without this a space that exactly
/// meets the brief's minimum would be refused. One micrometre is far below anything
/// a tape measure or ARKit can resolve.
private let fitTolerance = 1e-6

/// The levels that fit the measured space, each with the largest cell size it can use.
/// A level is absent if even its smallest cell does not fit. Brief section 7: "If the
/// space is too small, say so and offer the levels that fit."
public func fits(in space: MeasuredSpace) -> [LevelFit] {
    LevelKind.allCases.compactMap { level in
        let largestCell = min(space.width, space.depth) / Double(level.gridSide)
        guard largestCell >= level.cellRange.lowerBound - fitTolerance else { return nil }
        return LevelFit(level: level, cellSize: min(largestCell, level.cellRange.upperBound))
    }
}

/// The play area for `level` laid out in `space`, and the frame that converts positions
/// into it. The grid is centred in the measured rectangle, so spare space is shared
/// evenly on all sides. Returns nil if the level does not fit.
public func playArea(for level: LevelKind, in space: MeasuredSpace) -> (area: PlayArea, frame: PlayFrame)? {
    guard let fit = fits(in: space).first(where: { $0.level == level }) else { return nil }
    let side = level.gridSide
    let gridSide = Double(side) * fit.cellSize
    let marginU = (space.width - gridSide) / 2
    let marginV = (space.depth - gridSide) / 2
    let origin = space.corner + space.axisU * marginU + space.axisV * marginV
    let area = PlayArea(grid: PlayGrid(columns: side, rows: side), cellSize: fit.cellSize)
    return (area, PlayFrame(origin: origin, axisU: space.axisU, axisV: space.axisV))
}

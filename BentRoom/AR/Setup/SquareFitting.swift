import BentWorld

/// Slack, in metres, when comparing a square with a level's smallest cell. 2.7 m divided by 3 is not
/// always exactly 0.9 in binary floating point, so without this a square placed at the smallest size
/// could be refused. One micrometre is far below anything ARKit can resolve.
private let fitTolerance = 1e-6

/// The play area for `level` laid out in `square`, and the frame that converts positions into it. The
/// cells are the largest the level allows there, and the grid is centred, so spare space is shared evenly
/// on all sides. Returns nil if even the level's smallest cell does not fit.
public func playArea(for level: LevelKind, in square: PlacedSquare) -> (area: PlayArea, frame: PlayFrame)? {
    let cells = Double(level.gridSide)
    let largestCell = square.side / cells
    guard largestCell >= level.cellRange.lowerBound - fitTolerance else { return nil }
    let cellSize = min(max(largestCell, level.cellRange.lowerBound), level.cellRange.upperBound)
    let margin = (square.side - cells * cellSize) / 2
    let origin = square.corner + (square.axisU + square.axisV) * margin
    let area = PlayArea(grid: PlayGrid(columns: level.gridSide, rows: level.gridSide), cellSize: cellSize)
    return (area, PlayFrame(origin: origin, axisU: square.axisU, axisV: square.axisV))
}

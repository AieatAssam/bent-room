import BentWorld
import Foundation

/// Fits the clear rectangle to the path the player walks along its edges.
///
/// The fit uses the long straight pieces of the walk and ignores everything else. Turning on the
/// spot at a corner swings the phone along a short arc, and the start and end of the walk have
/// their own short swings, so none of those decide the fit.
public enum SpaceFitter {
    /// A straight piece of the walk must be at least this long. Brief section 7 sets the smallest
    /// space at 2 m, so a side is well over a metre, and a shorter piece is a swing. Our choice.
    static let minimumRun = 1.0
    /// Every point of a straight piece lies within this distance of the least-squares line through it.
    /// Phone jitter is about a centimetre. A turn on the spot leaves this band within a few
    /// decimetres. Our choice.
    static let straightTolerance = 0.04
    /// The two sides may differ from a right angle by at most this. Brief section 7 asks for a
    /// rectangle, and the walk is refused beyond about 15 degrees. Our choice.
    static let maximumPerpendicularError = Double.pi / 12
    /// The root-mean-square distance of the walked points from the two fitted sides, beyond which
    /// the walk is not a walk round a room. Our choice.
    static let maximumResidual = 0.02
    /// How far inside the rectangle a walked point may lie, away from its corners, before the walk
    /// is refused. A detour round an obstacle goes inside the rectangle. The brief sets no figure. Our choice.
    static let maximumInwardDeviation = 0.15
    /// The longest a phone is held ahead of the body, in metres. Our choice, from the device review's 0.3 to 0.5 m.
    static let maximumPhoneLead = 0.5
    /// Walked points within this distance of a corner are not tested for inward deviation. Turning on the
    /// spot swings the phone up to `maximumPhoneLead` from the body's corner, and the rectangle's corner is
    /// up to one lead from that, so two leads covers every swing. Our choice.
    static let cornerZone = 2 * maximumPhoneLead
    /// Two neighbouring pieces on the same line, within this angle, are one side. Sides that meet at a
    /// corner are at right angles, so they never join. Our choice.
    static let collinearAngle = Double.pi / 36
    /// The shortest side that counts as a wall of the clear space. The smallest level needs 2 m,
    /// so a side under half a metre is a stumble or noise, not a wall. Our choice.
    static let minimumSide = 0.5

    /// The length of each straight side the walk has made so far, in walking order. Only pieces of
    /// at least `minimumRun` count, so a side is reported once it is a metre long.
    public static func sideLengths(path: [Vec2]) -> [Double] {
        straightRuns(in: path).map(\.length)
    }

    /// Fits the clear rectangle to a walk that starts at a corner and follows its edges.
    ///
    /// The first point is where the player stood at the corner. The first two long straight
    /// pieces are the two sides, and they must be within `maximumPerpendicularError` of a right
    /// angle. The rectangle starts where the first side meets the corner, runs along the first side
    /// to the turn, and along the second side as far as the walk went. The room lies on the side
    /// the walk turns towards. Returns nil when the walk does not make two sides, the sides are not
    /// square to each other, either side is shorter than `minimumSide`, the walked points do not lie
    /// on the sides, or the walk strays inside the rectangle away from its edges.
    public static func fit(path: [Vec2]) -> MeasuredSpace? {
        guard let tap = path.first else { return nil }
        let runs = straightRuns(in: path)
        guard runs.count >= 2 else { return nil }
        let first = runs[0]
        let second = runs[1]

        // The side the second run lies on, as a unit normal to the first run. A left turn
        // puts the room on the left of the first side, and a right turn on the right.
        let leftOfFirst = first.direction.leftNormal
        let turnsLeft = second.direction.dot(leftOfFirst) >= 0
        let secondNormal = turnsLeft ? leftOfFirst : -leftOfFirst
        let error = atan2(secondNormal.cross(second.direction), secondNormal.dot(second.direction))
        guard abs(error) <= maximumPerpendicularError else { return nil }

        // Split the error between the two runs, so that the fitted sides are exactly square.
        let sideU = first.direction.rotated(by: error / 2)
        let sideV = turnsLeft ? sideU.leftNormal : -sideU.leftNormal

        // The first side's line passes through its centre, and the rectangle starts where the
        // player stood, moved onto that line.
        let origin = tap - sideU.leftNormal * ((tap - first.centre).dot(sideU.leftNormal))
        let firstLength = (second.centre - origin).dot(sideU)
        let secondLength = path[second.start...second.end]
            .map { ($0 - origin).dot(sideV) }
            .max() ?? 0
        guard firstLength >= minimumSide, secondLength >= minimumSide else { return nil }

        guard residual(path, first: first, second: second, origin: origin,
                       sideU: sideU, sideV: sideV, firstLength: firstLength) <= maximumResidual else { return nil }
        guard !strayInside(path, origin: origin, sideU: sideU, sideV: sideV,
                           firstLength: firstLength, secondLength: secondLength) else { return nil }

        // The frame is not mirrored: a left turn has the first side as u and the room on v, and a
        // right turn swaps them, which keeps the frame right-handed.
        if turnsLeft {
            return MeasuredSpace(corner: origin, axisU: sideU, axisV: sideV,
                                 width: firstLength, depth: secondLength)
        }
        return MeasuredSpace(corner: origin, axisU: sideV, axisV: sideU,
                             width: secondLength, depth: firstLength)
    }

    /// A straight piece of the walk: its first and last point in `path`, its unit direction in walking
    /// order, its centre and its length.
    private struct Run {
        let start: Int
        let end: Int
        let direction: Vec2
        let centre: Vec2
        let length: Double
    }

    /// Greedily takes the longest straight piece from each start, and keeps those of at least `minimumRun`.
    /// A piece that is too short is a swing, so the search moves on one point.
    private static func straightRuns(in path: [Vec2]) -> [Run] {
        var runs: [Run] = []
        var start = 0
        while start < path.count - 1 {
            var end = start + 1
            while end + 1 < path.count, isStraight(path, from: start, to: end + 1) {
                end += 1
            }
            if (path[end] - path[start]).length >= minimumRun {
                runs.append(run(in: path, from: start, to: end))
                start = end
            } else {
                start += 1
            }
        }
        return joinCollinear(runs, in: path).map { extended($0, in: path) }
    }

    /// Grows a piece outwards while its points stay on the line through its middle. The greedy search can
    /// stop short of a side's end, where the phone's swing at the corner has begun, or start late, so the
    /// ends are found from the middle, which is straight.
    private static func extended(_ piece: Run, in path: [Vec2]) -> Run {
        let quarter = (piece.end - piece.start) / 4
        let line = principalLine(path[(piece.start + quarter)...(piece.end - quarter)])
        let normal = line.direction.leftNormal
        func onLine(_ index: Int) -> Bool {
            let distance: Double = (path[index] - line.centre).dot(normal)
            return abs(distance) <= straightTolerance
        }
        var low = piece.start
        while low > 0, onLine(low - 1) {
            low -= 1
        }
        var high = piece.end
        while high + 1 < path.count, onLine(high + 1) {
            high += 1
        }
        return run(in: path, from: low, to: high)
    }

    /// Joins neighbouring pieces that run the same way along one line. The search can split a side in two
    /// when its first points are the tail of a swing, and the two halves are then collinear.
    private static func joinCollinear(_ runs: [Run], in path: [Vec2]) -> [Run] {
        var joined: [Run] = []
        for next in runs {
            if let last = joined.last, last.end == next.start, collinear(last, next) {
                joined[joined.count - 1] = run(in: path, from: last.start, to: next.end)
            } else {
                joined.append(next)
            }
        }
        return joined
    }

    private static func collinear(_ first: Run, _ second: Run) -> Bool {
        let lateral: Double = (second.centre - first.centre).dot(first.direction.leftNormal)
        return first.direction.dot(second.direction) > 0
            && abs(first.direction.cross(second.direction)) <= sin(collinearAngle)
            && abs(lateral) <= straightTolerance
    }

    /// Whether every point from `start` to `end` lies within `straightTolerance` of the least-squares line through them.
    private static func isStraight(_ path: [Vec2], from start: Int, to end: Int) -> Bool {
        guard (path[end] - path[start]).length > 0 else { return false }
        let line = principalLine(path[start...end])
        let normal = line.direction.leftNormal
        for index in start...end {
            let distance: Double = (path[index] - line.centre).dot(normal)
            if abs(distance) > straightTolerance { return false }
        }
        return true
    }

    /// The run from `start` to `end`. Its direction is the principal axis of its points, which
    /// averages out the jitter in any one of them, and points the way the walk goes.
    private static func run(in path: [Vec2], from start: Int, to end: Int) -> Run {
        let line = principalLine(path[start...end])
        let chord = path[end] - path[start]
        let direction = line.direction.dot(chord) < 0 ? -line.direction : line.direction
        return Run(start: start, end: end, direction: direction, centre: line.centre, length: chord.length)
    }

    /// The least-squares line through `points`: its centre, and its unit direction along the principal axis.
    private static func principalLine(_ points: ArraySlice<Vec2>) -> (centre: Vec2, direction: Vec2) {
        var sum = Vec2.zero
        for point in points {
            sum = sum + point
        }
        let centre = sum * (1 / Double(points.count))
        var sxx = 0.0
        var syy = 0.0
        var sxy = 0.0
        for point in points {
            let offset = point - centre
            sxx += offset.x * offset.x
            syy += offset.y * offset.y
            sxy += offset.x * offset.y
        }
        let angle = 0.5 * atan2(2 * sxy, sxx - syy)
        return (centre, Vec2(cos(angle), sin(angle)))
    }

    /// The root-mean-square distance of the walked points on the two sides from the fitted sides.
    private static func residual(_ path: [Vec2], first: Run, second: Run, origin: Vec2,
                                 sideU: Vec2, sideV: Vec2, firstLength: Double) -> Double {
        var sum = 0.0
        var count = 0.0
        for point in path[first.start...first.end] {
            let distance = (point - origin).dot(sideV)
            sum += distance * distance
            count += 1
        }
        for point in path[second.start...second.end] {
            let distance = (point - origin).dot(sideU) - firstLength
            sum += distance * distance
            count += 1
        }
        return (sum / count).squareRoot()
    }

    /// Whether a walked point lies inside the rectangle, away from its corners, and more than
    /// `maximumInwardDeviation` from every one of its edges. Such a point is a detour that the
    /// rectangle would cover, and the walk is refused.
    private static func strayInside(_ path: [Vec2], origin: Vec2, sideU: Vec2, sideV: Vec2,
                                    firstLength: Double, secondLength: Double) -> Bool {
        let corners = [Vec2(0, 0), Vec2(firstLength, 0), Vec2(0, secondLength), Vec2(firstLength, secondLength)]
        for point in path {
            let offset = point - origin
            let u = offset.dot(sideU)
            let v = offset.dot(sideV)
            guard u >= 0, u <= firstLength, v >= 0, v <= secondLength else { continue }
            let inside = Vec2(u, v)
            guard !corners.contains(where: { ($0 - inside).length < cornerZone }) else { continue }
            if min(u, firstLength - u, v, secondLength - v) > maximumInwardDeviation { return true }
        }
        return false
    }
}

private extension Vec2 {
    /// The unit vector turned a quarter turn anticlockwise.
    var leftNormal: Vec2 { Vec2(-y, x) }

    func rotated(by angle: Double) -> Vec2 {
        Vec2(x * cos(angle) - y * sin(angle), x * sin(angle) + y * cos(angle))
    }
}

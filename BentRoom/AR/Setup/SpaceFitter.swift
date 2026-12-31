import BentWorld
import Foundation

/// Fits the clear rectangle to the path the player walks along its edges.
public enum SpaceFitter {
    /// The length of path used to measure a heading. Brief section 7 has the player walk
    /// the edge; 0.3 m is long enough that a few centimetres of jitter moves the heading
    /// by only about 2 degrees, and short enough to spot a corner quickly. Our choice.
    static let headingBaseline = 0.3
    /// A heading this far from the first run counts as a turn. A room's corner is 90
    /// degrees, so 45 degrees is halfway, while walking wobbles by a few degrees. Our choice.
    static let turnThreshold = Double.pi / 4
    /// The shortest side that counts as a wall of the clear space. The smallest level
    /// needs 2 m, so a side under half a metre is a stumble or noise, not a wall. Our choice.
    static let minimumSide = 0.5

    /// Fits the clear rectangle to a walk that starts at a corner and follows its edges.
    ///
    /// The first point is the corner. The walk goes out along one side, turns, and
    /// walks along the next. The room lies on the side the walk turns towards. Returns
    /// nil if the walk never turns, or if either side is shorter than `minimumSide`.
    public static func fit(path: [Vec2]) -> MeasuredSpace? {
        guard let corner = path.first, path.count > 1 else { return nil }
        // The first run's heading is taken once the walk is far enough from the corner to measure it.
        guard let first = (1..<path.count).first(where: { chord(in: path, endingAt: $0) != nil }),
              let initial = chord(in: path, endingAt: first)?.direction else { return nil }
        // The first point where the heading has turned past the threshold marks the corner.
        guard let turn = (first..<path.count).first(where: { index in
                  guard let heading = chord(in: path, endingAt: index) else { return false }
                  return heading.direction.dot(initial) < cos(turnThreshold)
              }),
              let turned = chord(in: path, endingAt: turn) else { return nil }
        // The first run ends where its heading is measured from, which is just before the corner.
        guard turned.start > 0 else { return nil }
        let run = firstRunDirection(in: path, corner: corner, endingAt: turned.start)
        // The walk turns towards the room, so the room is on that side of the first run.
        // The two axes are ordered so that the frame is not mirrored.
        let turnsLeft = run.cross(turned.direction) > 0
        let axisU = turnsLeft ? run : Vec2(run.y, -run.x)
        let axisV = turnsLeft ? Vec2(-run.y, run.x) : run
        var width = 0.0
        var depth = 0.0
        for point in path {
            let offset = point - corner
            width = max(width, offset.dot(axisU))
            depth = max(depth, offset.dot(axisV))
        }
        guard width >= minimumSide, depth >= minimumSide else { return nil }
        return MeasuredSpace(corner: corner, axisU: axisU, axisV: axisV, width: width, depth: depth)
    }

    /// The heading over the last `headingBaseline` metres of the path, ending at `index`,
    /// with the index where that stretch starts. Nil if the path has not gone that far yet.
    private static func chord(in path: [Vec2], endingAt index: Int)
        -> (direction: Vec2, start: Int)? {
        var start = index
        while start > 0, (path[index] - path[start]).length < headingBaseline {
            start -= 1
        }
        let chord = path[index] - path[start]
        guard chord.length >= headingBaseline else { return nil }
        return (chord * (1 / chord.length), start)
    }

    /// The direction of the first run, as the least-squares line through the corner and
    /// the run's points. Averaging over the whole run cancels out the jitter in any one sample.
    private static func firstRunDirection(in path: [Vec2], corner: Vec2, endingAt end: Int) -> Vec2 {
        var sxx = 0.0
        var syy = 0.0
        var sxy = 0.0
        for point in path[...end] {
            let offset = point - corner
            sxx += offset.x * offset.x
            syy += offset.y * offset.y
            sxy += offset.x * offset.y
        }
        // The principal axis of the scatter of points is the direction of the line through them.
        let angle = 0.5 * atan2(2 * sxy, sxx - syy)
        var direction = Vec2(cos(angle), sin(angle))
        if direction.dot(path[end] - corner) < 0 {
            direction = -direction
        }
        return direction
    }
}

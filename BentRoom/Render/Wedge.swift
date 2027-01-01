import BentWorld

/// An angular sector of plan-view directions, seen from the eye.
///
/// `.full` is the whole circle. `.sector` is a sector narrower than 180 degrees that runs
/// anticlockwise from `right` to `left`. Both directions are relative to the eye, and
/// `right.cross(left) > 0` always holds. Lengths of the directions do not matter.
public enum Wedge: Hashable, Sendable {
    case full
    case sector(right: Vec2, left: Vec2)

    /// Whether `direction`, relative to the eye, lies in the wedge. Boundaries count as inside.
    public func contains(_ direction: Vec2) -> Bool {
        switch self {
        case .full:
            return true
        case let .sector(right, left):
            // A direction is anticlockwise of `right` when cross(right, d) >= 0, and
            // clockwise of `left` when cross(d, left) >= 0. Both hold only inside the sector,
            // because the sector is narrower than 180 degrees.
            return right.cross(direction) >= 0 && direction.cross(left) >= 0
        }
    }

    /// The directions inside both wedges, or nil if they share no width.
    ///
    /// Two sectors that overlap must each have one boundary inside the other, so the new
    /// right boundary is the later of the two right boundaries and the new left boundary is
    /// the earlier of the two left boundaries. No angles are measured.
    public func intersection(_ other: Wedge) -> Wedge? {
        switch (self, other) {
        case (.full, _):
            return other
        case (_, .full):
            return self
        case let (.sector(myRight, myLeft), .sector(theirRight, theirLeft)):
            let right: Vec2
            if contains(theirRight) {
                right = theirRight
            } else if other.contains(myRight) {
                right = myRight
            } else {
                return nil
            }
            let left: Vec2
            if other.contains(myLeft) {
                left = myLeft
            } else if contains(theirLeft) {
                left = theirLeft
            } else {
                return nil
            }
            // Zero or negative width means the two sectors only touch, or do not overlap.
            guard right.cross(left) > 0 else { return nil }
            return .sector(right: right, left: left)
        }
    }

    /// The directions from `eye` that pass through the segment from `left` to `right`, as a
    /// viewer on the near side sees it. Nil if the eye is on the far side of the segment's line,
    /// or on that line, because then nothing is seen through it.
    public static func through(from eye: Vec2, left: Vec2, right: Vec2) -> Wedge? {
        let leftDirection = left - eye
        let rightDirection = right - eye
        guard rightDirection.cross(leftDirection) > 0 else { return nil }
        return .sector(right: rightDirection, left: leftDirection)
    }

    /// Two inward-pointing unit normals of the wedge's clip planes, which pass through the eye.
    /// A point `p` is inside the wedge exactly when `n.dot(p - eye) >= 0` for both normals.
    /// Nil for `.full`, which needs no clipping.
    public var clipNormals: (Vec2, Vec2)? {
        guard case let .sector(right, left) = self else { return nil }
        // cross(right, p) = (-right.y, right.x) . p. Its sign is positive on the anticlockwise
        // side of `right`, which is the inside of the wedge.
        let rightNormal = Wedge.unit(Vec2(-right.y, right.x))
        // cross(p, left) = (left.y, -left.x) . p. Its sign is positive on the clockwise side
        // of `left`, which is the inside of the wedge.
        let leftNormal = Wedge.unit(Vec2(left.y, -left.x))
        return (rightNormal, leftNormal)
    }

    private static func unit(_ v: Vec2) -> Vec2 {
        v * (1 / v.length)
    }
}

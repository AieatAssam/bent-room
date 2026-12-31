import Foundation

/// The bent level: rooms of the {4,5} hyperbolic tiling, five meeting at every pillar.
///
/// Each room is placed by a 3x3 Lorentz matrix acting on points (x, y, t) of the
/// hyperboloid x² + y² − t² = −1. The start room is the identity, and its centre
/// is the point (0, 0, 1). Two rooms are the same room when their centres coincide.
///
/// Rooms are flat in their own coordinates, so the curvature is concentrated at the
/// pillars rather than spread evenly. This is a hyperbolic tiling, not smooth space.
public struct HyperbolicGraph: RoomGraph {
    /// Rooms are built out to this many doorways from the start, by default.
    public static let defaultBuildRadius = 8
    /// Doors are open out to this many doorways from the start, by default.
    /// Beyond it, doors are shut and the rooms cannot be walked.
    public static let defaultOpenRadius = 4

    /// Distance between adjacent room centres: 2 acosh(cos(π/5) / sin(π/4)), about 1.0613.
    /// This is the general {p,q} formula with p = 4 sides per room and q = 5 rooms per pillar.
    static let stepDistance = 2 * acosh(cos(Double.pi / 5) / sin(Double.pi / 4))
    /// Two room centres closer than this, in hyperboloid coordinates, are the same room.
    static let matchTolerance = 0.001
    /// One quarter turn, in radians.
    static let quarterTurn = Double.pi / 2

    public let start = RoomID(0)
    /// The number of walkable rooms. They have indices 0..<roomCount, in breadth-first order.
    public let roomCount: Int
    /// The number of rooms built, including those beyond the open radius.
    public let builtRoomCount: Int
    private let openRadius: Int
    /// Graph distance from the start room, indexed by room.
    private let distances: [Int]
    /// For each room, the join through each edge, indexed by `Edge.rawValue`. Nil where
    /// the neighbour lies beyond the build radius.
    private let joins: [[Join?]]

    /// Builds the graph in double precision. Takes well under a second in release builds.
    public init(buildRadius: Int = HyperbolicGraph.defaultBuildRadius,
                openRadius: Int = HyperbolicGraph.defaultOpenRadius) {
        self.openRadius = openRadius

        var index = RoomIndex()
        index.append(.identity)
        var distances = [0]
        // Breadth-first growth: a candidate room is new only if no existing room has its centre.
        var next = 0
        while next < index.placements.count {
            let room = next
            next += 1
            guard distances[room] < buildRadius else { continue }
            for edge in Edge.allCases {
                let candidate = index.placements[room] * HyperbolicGraph.step(through: edge)
                if index.find(candidate) == nil {
                    index.append(candidate)
                    distances.append(distances[room] + 1)
                }
            }
        }

        // Second pass: every room's doorways, now that all the rooms are known.
        let placements = index.placements
        let joins: [[Join?]] = placements.indices.map { room in
            Edge.allCases.map { edge -> Join? in
                let candidate = placements[room] * HyperbolicGraph.step(through: edge)
                guard let target = index.find(candidate) else { return nil }
                // The candidate and the target share a centre, so their relative
                // placement fixes the t axis and is a rotation by a multiple of a quarter turn.
                let relative = placements[target].lorentzInverse * candidate
                let turns = Int((relative.rotationAngle / HyperbolicGraph.quarterTurn).rounded())
                // The target's frame is turned by `turns` quarter turns relative to the
                // candidate, so the join undoes that turn.
                return Join(room: RoomID(target), transform: D4(quarterTurns: -turns))
            }
        }

        self.distances = distances
        self.joins = joins
        self.builtRoomCount = distances.count
        self.roomCount = distances.filter { $0 <= openRadius }.count
    }

    /// Graph distance from the start room, in doorways.
    public func distance(of room: RoomID) -> Int {
        distances[room.index]
    }

    /// The join through `edge`, or nil where the door is shut.
    public func neighbour(of room: RoomID, through edge: Edge) -> Join? {
        guard distance(of: room) <= openRadius,
              let join = builtNeighbour(of: room, through: edge),
              distance(of: join.room) <= openRadius else {
            return nil
        }
        return join
    }

    /// The join through `edge`, ignoring shut doors. Nil only at the edge of what was built.
    public func builtNeighbour(of room: RoomID, through edge: Edge) -> Join? {
        joins[room.index][edge.rawValue]
    }

    /// The placement step across `edge` from a room's own frame: rotate so that the
    /// edge points east, boost east by `stepDistance`, then rotate back.
    static func step(through edge: Edge) -> Matrix3 {
        let turn = Double(edge.rawValue) * quarterTurn
        return .rotation(turn) * .boostX(stepDistance) * .rotation(-turn)
    }

    /// A 3x3 matrix acting on column vectors (x, y, t).
    struct Matrix3 {
        /// Row-major entries: `rows[row][column]`.
        var rows: [[Double]]

        static let identity = Matrix3(rows: [[1, 0, 0], [0, 1, 0], [0, 0, 1]])

        static func * (a: Matrix3, b: Matrix3) -> Matrix3 {
            Matrix3(rows: (0..<3).map { r in
                (0..<3).map { c in
                    var sum = 0.0
                    for k in 0..<3 { sum += a.rows[r][k] * b.rows[k][c] }
                    return sum
                }
            })
        }

        /// Rotation about the t axis by `angle` radians, anticlockwise in the x-y plane.
        static func rotation(_ angle: Double) -> Matrix3 {
            let c = cos(angle)
            let s = sin(angle)
            return Matrix3(rows: [[c, -s, 0], [s, c, 0], [0, 0, 1]])
        }

        /// Boost along x by rapidity `d`: the hyperbolic translation that moves the origin
        /// to (sinh d, 0, cosh d).
        static func boostX(_ d: Double) -> Matrix3 {
            let c = cosh(d)
            let s = sinh(d)
            return Matrix3(rows: [[c, 0, s], [0, 1, 0], [s, 0, c]])
        }

        /// The inverse of a Lorentz matrix G is J Gᵀ J, where J = diag(1, 1, −1).
        var lorentzInverse: Matrix3 {
            let sign = [1.0, 1.0, -1.0]
            return Matrix3(rows: (0..<3).map { r in
                (0..<3).map { c in sign[r] * rows[c][r] * sign[c] }
            })
        }

        /// Where this placement puts the room centre (0, 0, 1).
        var centre: [Double] {
            [rows[0][2], rows[1][2], rows[2][2]]
        }

        /// The angle of the rotation part, for a matrix that fixes the t axis.
        var rotationAngle: Double {
            atan2(rows[1][0], rows[0][0])
        }
    }

    /// Finds rooms by centre. Rooms are at least `stepDistance` apart, far more than
    /// `matchTolerance`, so each tolerance-sized bucket holds at most one room.
    private struct RoomIndex {
        private(set) var placements: [Matrix3] = []
        private var buckets: [Bucket: Int] = [:]

        mutating func append(_ placement: Matrix3) {
            buckets[Bucket(placement.centre)] = placements.count
            placements.append(placement)
        }

        /// The index of the room whose centre matches `placement`'s, if any.
        /// Only the 27 buckets around the candidate's bucket can hold a match.
        func find(_ placement: Matrix3) -> Int? {
            let centre = placement.centre
            let home = Bucket(centre)
            for dx in -1...1 {
                for dy in -1...1 {
                    for dt in -1...1 {
                        let key = Bucket(x: home.x + dx, y: home.y + dy, t: home.t + dt)
                        guard let room = buckets[key] else { continue }
                        let other = placements[room].centre
                        let gap = ((centre[0] - other[0]) * (centre[0] - other[0])
                            + (centre[1] - other[1]) * (centre[1] - other[1])
                            + (centre[2] - other[2]) * (centre[2] - other[2])).squareRoot()
                        if gap < HyperbolicGraph.matchTolerance { return room }
                    }
                }
            }
            return nil
        }
    }

    /// A tolerance-sized box of centre coordinates, used as a spatial hash key.
    private struct Bucket: Hashable {
        let x: Int
        let y: Int
        let t: Int

        init(x: Int, y: Int, t: Int) {
            self.x = x
            self.y = y
            self.t = t
        }

        init(_ centre: [Double]) {
            let size = HyperbolicGraph.matchTolerance
            self.init(x: Int((centre[0] / size).rounded(.down)),
                      y: Int((centre[1] / size).rounded(.down)),
                      t: Int((centre[2] / size).rounded(.down)))
        }
    }
}

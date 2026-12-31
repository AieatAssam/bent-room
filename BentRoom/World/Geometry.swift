/// Plan-view geometry shared by every module. x points east, y points north, in metres.
public struct Vec2: Hashable, Sendable {
    public var x: Double
    public var y: Double

    public init(_ x: Double, _ y: Double) {
        self.x = x
        self.y = y
    }

    public static let zero = Vec2(0, 0)

    public static func + (a: Vec2, b: Vec2) -> Vec2 { Vec2(a.x + b.x, a.y + b.y) }
    public static func - (a: Vec2, b: Vec2) -> Vec2 { Vec2(a.x - b.x, a.y - b.y) }
    public static func * (a: Vec2, s: Double) -> Vec2 { Vec2(a.x * s, a.y * s) }
    public static prefix func - (a: Vec2) -> Vec2 { Vec2(-a.x, -a.y) }

    public func dot(_ b: Vec2) -> Double { x * b.x + y * b.y }
    /// z component of the 3D cross product; positive when `b` is anticlockwise from `self`.
    public func cross(_ b: Vec2) -> Double { x * b.y - y * b.x }
    public var length: Double { (x * x + y * y).squareRoot() }
}

/// One side of a square room or cell, numbered anticlockwise from east.
public enum Edge: Int, CaseIterable, Hashable, Sendable {
    case east = 0, north, west, south

    public var opposite: Edge { rotated(byQuarterTurns: 2) }

    /// Anticlockwise rotation; negative values turn clockwise.
    public func rotated(byQuarterTurns turns: Int) -> Edge {
        Edge(rawValue: ((rawValue + turns) % 4 + 4) % 4)!
    }

    /// Unit step towards this edge.
    public var direction: Vec2 {
        switch self {
        case .east: Vec2(1, 0)
        case .north: Vec2(0, 1)
        case .west: Vec2(-1, 0)
        case .south: Vec2(0, -1)
        }
    }
}

/// A symmetry of the square: flip north and south if `mirrored`, then turn
/// anticlockwise by `quarterTurns`. The flip is applied first.
public struct D4: Hashable, Sendable {
    public let quarterTurns: Int
    public let mirrored: Bool

    public init(quarterTurns: Int, mirrored: Bool = false) {
        self.quarterTurns = ((quarterTurns % 4) + 4) % 4
        self.mirrored = mirrored
    }

    public static let identity = D4(quarterTurns: 0)

    public func apply(_ v: Vec2) -> Vec2 {
        let f = mirrored ? Vec2(v.x, -v.y) : v
        switch quarterTurns {
        case 0: return f
        case 1: return Vec2(-f.y, f.x)
        case 2: return Vec2(-f.x, -f.y)
        default: return Vec2(f.y, -f.x)
        }
    }

    public func apply(_ edge: Edge) -> Edge {
        let flipped = mirrored ? Edge(rawValue: (4 - edge.rawValue) % 4)! : edge
        return flipped.rotated(byQuarterTurns: quarterTurns)
    }

    /// The symmetry that applies `other` first and then `self`.
    public func composed(with other: D4) -> D4 {
        // R(a) F^m R(b) F^n = R(a ± b) F^(m xor n): moving a turn past the flip reverses it.
        D4(quarterTurns: quarterTurns + (mirrored ? -other.quarterTurns : other.quarterTurns),
           mirrored: mirrored != other.mirrored)
    }

    public var inverse: D4 {
        mirrored ? self : D4(quarterTurns: -quarterTurns)
    }
}

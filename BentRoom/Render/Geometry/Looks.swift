import BentWorld

/// The eight wall tones. Each has its own dark ink for the object and sign. The ink is much
/// darker than its wall, so the two differ in lightness as well as hue.
public enum WallColour: Int, CaseIterable, Sendable {
    case coral, mustard, sage, teal, sky, lilac, rose, slate

    /// Linear RGB paper tone. Muted, and distinct from one another in hue and lightness.
    public var tone: SIMD3<Float> {
        switch self {
        case .coral: return SIMD3(0.86, 0.45, 0.38)
        case .mustard: return SIMD3(0.84, 0.66, 0.22)
        case .sage: return SIMD3(0.56, 0.68, 0.52)
        case .teal: return SIMD3(0.20, 0.55, 0.55)
        case .sky: return SIMD3(0.52, 0.72, 0.88)
        case .lilac: return SIMD3(0.68, 0.58, 0.82)
        case .rose: return SIMD3(0.90, 0.66, 0.72)
        case .slate: return SIMD3(0.45, 0.50, 0.56)
        }
    }

    /// Dark ink for the object and sign, linear RGB. Chosen to contrast with `tone` in lightness.
    public var ink: SIMD3<Float> {
        switch self {
        case .coral: return SIMD3(0.05, 0.12, 0.14)
        case .mustard: return SIMD3(0.10, 0.07, 0.18)
        case .sage: return SIMD3(0.16, 0.04, 0.14)
        case .teal: return SIMD3(0.22, 0.05, 0.03)
        case .sky: return SIMD3(0.14, 0.09, 0.03)
        case .lilac: return SIMD3(0.07, 0.13, 0.04)
        case .rose: return SIMD3(0.03, 0.12, 0.10)
        case .slate: return SIMD3(0.20, 0.09, 0.02)
        }
    }
}

/// How one room looks: its colours, its hanging object and its sign.
public struct RoomLook: Hashable, Sendable {
    public let palette: Palette
    public let object: ObjectKind
    public let glyph: Glyph

    public init(wall: WallColour, object: ObjectKind, glyph: Glyph) {
        self.palette = Looks.palette(wall: wall)
        self.object = object
        self.glyph = glyph
    }
}

/// The looks of rooms: derived from a room's index, so a room never changes between visits.
public enum Looks {
    /// The palette for a room with the given wall colour. Colours are indexed by `Material`.
    public static func palette(wall: WallColour) -> Palette {
        Palette(colours: Material.allCases.map { colour($0, wall: wall) })
    }

    /// The fixed look of the loop room.
    public static let loop = RoomLook(wall: .slate, object: .spiral, glyph: .two)
    /// The fixed look of the flip room. It differs from `loop` in every part.
    public static let flip = RoomLook(wall: .rose, object: .lScreen, glyph: .seven)

    /// The looks of the Bent graph's walkable rooms, indexed by `RoomID.index`. Built once.
    private static let bentLooks = assign(graph: HyperbolicGraph())

    /// The looks of the first `roomCount` rooms of the Bent graph, indexed by `RoomID.index`.
    /// Rooms are numbered breadth first, so the looks of a smaller graph are a prefix of these.
    public static func bent(roomCount: Int) -> [RoomLook] {
        precondition(roomCount <= bentLooks.count, "the Bent graph has \(bentLooks.count) walkable rooms")
        return Array(bentLooks.prefix(roomCount))
    }

    /// Looks for the walkable rooms of `graph`, so the result depends only on the graph. Rooms are
    /// taken in index order, and each room's look is chosen against the rooms already chosen:
    /// - its glyph differs from every room within two doors;
    /// - its wall colour and object differ from every joined room;
    /// - its wall colour and object differ from the rooms within two doors where possible;
    /// - its whole triple of wall, object and glyph is unique.
    static func assign(graph: any RoomGraph) -> [RoomLook] {
        let count = graph.roomCount
        let adjacent: [Set<Int>] = (0..<count).map { room in
            Set(Edge.allCases.compactMap { graph.neighbour(of: RoomID(room), through: $0)?.room.index })
                .filter { $0 < count && $0 != room }
        }
        let nearby: [Set<Int>] = (0..<count).map { room in
            adjacent[room].reduce(into: adjacent[room]) { $0.formUnion(adjacent[$1]) }.subtracting([room])
        }
        let wallAndObjects = WallColour.allCases.flatMap { wall in ObjectKind.allCases.map { (wall, $0) } }

        var walls: [WallColour] = []
        var objects: [ObjectKind] = []
        var glyphs: [Glyph] = []
        var used = Set<RoomLook>()
        for room in 0..<count {
            let earlierAdjacent = adjacent[room].filter { $0 < room }
            let earlierNearby = nearby[room].filter { $0 < room }

            guard let glyph = pick(Glyph.allCases, start: room,
                                   require: { glyph in !earlierNearby.contains { glyphs[$0] == glyph } },
                                   prefer: { _ in true }) else {
                preconditionFailure("no glyph is free within two doors of room \(room)")
            }
            guard let choice = pick(wallAndObjects, start: room,
                                    require: { pair in
                                        !earlierAdjacent.contains { walls[$0] == pair.0 || objects[$0] == pair.1 }
                                            && !used.contains(RoomLook(wall: pair.0, object: pair.1, glyph: glyph))
                                    },
                                    prefer: { pair in
                                        !earlierNearby.contains { walls[$0] == pair.0 || objects[$0] == pair.1 }
                                    }) else {
                preconditionFailure("no wall colour and object are free of the joined rooms of room \(room)")
            }
            let (wall, object) = choice

            walls.append(wall)
            objects.append(object)
            glyphs.append(glyph)
            used.insert(RoomLook(wall: wall, object: object, glyph: glyph))
        }
        return (0..<count).map { RoomLook(wall: walls[$0], object: objects[$0], glyph: glyphs[$0]) }
    }

    /// The first option, counting round from `start`, that passes `require` and, if any does,
    /// also passes `prefer`. Nil when no option passes `require`.
    private static func pick<T>(_ options: [T], start: Int, require: (T) -> Bool, prefer: (T) -> Bool) -> T? {
        let order = (0..<options.count).map { options[(start + $0) % options.count] }
        return order.first { require($0) && prefer($0) } ?? order.first(where: require)
    }

    /// The floor's own card colour, before the room's wall tone is mixed in.
    static let floorTan = SIMD3<Float>(0.55, 0.43, 0.31)
    /// How much of the wall tone the floor takes. With the phone tilted down the floor fills far more
    /// of the view than the walls, so it has to help say which room this is.
    static let floorWallShare: Float = 0.3

    /// The colour of one material in a room of the given wall colour.
    private static func colour(_ material: Material, wall: WallColour) -> SIMD3<Float> {
        switch material {
        case .wall: return wall.tone
        case .floor: return floorTan + (wall.tone - floorTan) * floorWallShare
        case .ceiling: return SIMD3(0.95, 0.94, 0.91)
        case .pillar: return wall.tone * 0.6
        case .object, .sign: return wall.ink
        case .door: return SIMD3(0.42, 0.27, 0.14)
        case .railing: return SIMD3(0.06, 0.06, 0.07)
        case .prop: return SIMD3(0.95, 0.45, 0.12)
        case .figure: return SIMD3(0.20, 0.20, 0.23)
        case .chalk: return SIMD3(0.92, 0.92, 0.88)
        case .doorTrim: return SIMD3(0.20, 0.12, 0.06)
        case .figureHead: return SIMD3(0.80, 0.74, 0.62)
        case .figureLimb: return SIMD3(0.36, 0.38, 0.44)
        }
    }
}

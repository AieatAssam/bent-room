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

    /// The look of every room, indexed by `RoomID.index`.
    ///
    /// The wall colour steps by one each room, and the object steps by one or two, so
    /// neighbouring rooms differ in both. The glyph steps by one through twelve. Two rooms
    /// share a wall and an object only 64 apart, and their glyphs differ there because 64 is
    /// not a multiple of 12. So all 109 rooms get different triples.
    public static func bent(roomCount: Int) -> [RoomLook] {
        let walls = WallColour.allCases
        let objects = ObjectKind.allCases
        let glyphs = Glyph.allCases
        return (0..<roomCount).map { i in
            RoomLook(wall: walls[i % walls.count],
                     object: objects[(i + i / walls.count) % objects.count],
                     glyph: glyphs[i % glyphs.count])
        }
    }

    /// The colour of one material in a room of the given wall colour.
    private static func colour(_ material: Material, wall: WallColour) -> SIMD3<Float> {
        switch material {
        case .wall: return wall.tone
        case .floor: return SIMD3(0.55, 0.43, 0.31)
        case .ceiling: return SIMD3(0.95, 0.94, 0.91)
        case .pillar: return wall.tone * 0.6
        case .object, .sign: return wall.ink
        case .door: return SIMD3(0.42, 0.27, 0.14)
        case .railing: return SIMD3(0.06, 0.06, 0.07)
        case .prop: return SIMD3(0.95, 0.45, 0.12)
        case .figure: return SIMD3(0.20, 0.20, 0.23)
        }
    }
}

import BentWorld

/// A 4x4 matrix of Floats in column-major order, acting on column vectors.
public struct Mat4: Hashable, Sendable {
    public var columns: [SIMD4<Float>]

    public init(columns c0: SIMD4<Float>, _ c1: SIMD4<Float>, _ c2: SIMD4<Float>, _ c3: SIMD4<Float>) {
        columns = [c0, c1, c2, c3]
    }

    public static let identity = Mat4(columns: SIMD4(1, 0, 0, 0), SIMD4(0, 1, 0, 0),
                                      SIMD4(0, 0, 1, 0), SIMD4(0, 0, 0, 1))

    public static func * (m: Mat4, v: SIMD4<Float>) -> SIMD4<Float> {
        m.columns[0] * v.x + m.columns[1] * v.y + m.columns[2] * v.z + m.columns[3] * v.w
    }

    public static func * (a: Mat4, b: Mat4) -> Mat4 {
        Mat4(columns: a * b.columns[0], a * b.columns[1], a * b.columns[2], a * b.columns[3])
    }

    /// Transforms a point (w = 1) and drops w. Only valid for affine matrices.
    public func transformPoint(_ p: SIMD3<Float>) -> SIMD3<Float> {
        let r = self * SIMD4(p.x, p.y, p.z, 1)
        return SIMD3(r.x, r.y, r.z)
    }
}

/// What a surface is made of. The colour comes from the drawing room's `Palette`.
public enum Material: UInt32, CaseIterable, Sendable {
    case wall, floor, ceiling, pillar, object, sign, door, railing, prop, figure
}

public struct MeshVertex: Hashable, Sendable {
    public var position: SIMD3<Float>
    /// Baked light reaching this point, 0 (black) to 1 (fully lit).
    public var light: Float
    public var material: Material

    public init(position: SIMD3<Float>, light: Float, material: Material) {
        self.position = position
        self.light = light
        self.material = material
    }
}

/// Triangles in a room's own 3D coordinates. Front faces wind anticlockwise seen from outside.
public struct Mesh: Sendable {
    public var vertices: [MeshVertex]
    public var indices: [UInt32]

    public init(vertices: [MeshVertex] = [], indices: [UInt32] = []) {
        self.vertices = vertices
        self.indices = indices
    }
}

/// One colour per `Material`, in linear RGB, indexed by `Material.rawValue`.
public struct Palette: Hashable, Sendable {
    public var colours: [SIMD3<Float>]

    public init(colours: [SIMD3<Float>]) {
        precondition(colours.count == Material.allCases.count)
        self.colours = colours
    }

    public subscript(material: Material) -> SIMD3<Float> {
        colours[Int(material.rawValue)]
    }
}

/// Names a mesh. Renderers cache meshes by key; `MeshSource` builds them on demand.
public struct MeshKey: Hashable, Sendable {
    public let name: String
    public init(_ name: String) { self.name = name }
}

public protocol MeshSource: Sendable {
    func mesh(for key: MeshKey) -> Mesh
}

/// The two vertical planes through the eye that bound a wedge. A point `p` (3D, in the
/// frame the scene is drawn in) is kept when `dot(n, p - eye) >= 0` for both normals.
public struct WedgeClip: Hashable, Sendable {
    public let first: SIMD3<Float>
    public let second: SIMD3<Float>

    public init(_ first: SIMD3<Float>, _ second: SIMD3<Float>) {
        self.first = first
        self.second = second
    }
}

/// One mesh to draw.
public struct DrawItem: Hashable, Sendable {
    public var mesh: MeshKey
    /// Mesh coordinates to scene coordinates (the 3D frame of the room the player is in).
    public var model: Mat4
    /// Nil for the player's own room, which is never clipped.
    public var clip: WedgeClip?
    /// True when `model` has a negative determinant, so face culling must flip.
    public var mirrored: Bool
    public var palette: Palette
    /// The plan-view instance this item belongs to: which room, and where that room sits in
    /// the scene's plan coordinates. The reference caster draws the item only for rays that
    /// are walking through exactly that instance.
    public var room: RoomID
    public var placement: Placement

    public init(mesh: MeshKey, model: Mat4, clip: WedgeClip?, mirrored: Bool, palette: Palette,
                room: RoomID, placement: Placement) {
        self.mesh = mesh
        self.model = model
        self.clip = clip
        self.mirrored = mirrored
        self.palette = palette
        self.room = room
        self.placement = placement
    }
}

public struct Camera: Hashable, Sendable {
    /// Eye position in scene coordinates.
    public var eye: SIMD3<Float>
    /// Scene coordinates to camera coordinates (camera looks down −z, y up).
    public var view: Mat4
    /// Camera coordinates to clip space with depth 0 (near) to 1 (far), as Metal expects.
    public var projection: Mat4

    public init(eye: SIMD3<Float>, view: Mat4, projection: Mat4) {
        self.eye = eye
        self.view = view
        self.projection = projection
    }
}

/// Linear fog by horizontal (plan-view) distance from the eye: none up to `start`, solid
/// `colour` from `end`. Height is ignored, so the floor at the player's feet is never
/// fogged, and the fog lines up with the plan-view depth limit it has to hide.
public struct Fog: Hashable, Sendable {
    public var colour: SIMD3<Float>
    public var start: Float
    public var end: Float

    public init(colour: SIMD3<Float>, start: Float, end: Float) {
        self.colour = colour
        self.start = start
        self.end = end
    }

    /// 0 where there is no fog, 1 where the fog hides everything.
    /// `distance` is the horizontal distance from the eye, in metres.
    public func amount(atDistance distance: Float) -> Float {
        min(max((distance - start) / (end - start), 0), 1)
    }
}

/// Everything a renderer needs for one frame. Pixels that no item covers show `fog.colour`.
public struct FrameScene: Sendable {
    public var items: [DrawItem]
    public var camera: Camera
    public var fog: Fog
    /// The room the eye is in, where it sits in the scene's plan coordinates, and the
    /// plan-view layout. The reference caster starts its ray walk from these.
    public var eyeRoom: RoomID
    public var eyePlacement: Placement
    public var layout: RoomLayout

    public init(items: [DrawItem], camera: Camera, fog: Fog, eyeRoom: RoomID,
                eyePlacement: Placement, layout: RoomLayout) {
        self.items = items
        self.camera = camera
        self.fog = fog
        self.eyeRoom = eyeRoom
        self.eyePlacement = eyePlacement
        self.layout = layout
    }
}

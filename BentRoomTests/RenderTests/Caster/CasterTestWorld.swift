import BentWorld
@testable import BentRender

/// Serves the test's meshes by name.
struct CasterTestMeshes: MeshSource {
    let meshes: [MeshKey: Mesh]

    func mesh(for key: MeshKey) -> Mesh {
        meshes[key] ?? Mesh()
    }
}

/// Accumulates a mesh from quads, each split into two triangles.
struct CasterTestMeshBuilder {
    private var vertices: [MeshVertex] = []
    private var indices: [UInt32] = []

    /// Adds a quad whose corners are given in order around it.
    mutating func quad(_ corners: [SIMD3<Float>], light: Float, material: Material) {
        let base = UInt32(vertices.count)
        vertices += corners.map { MeshVertex(position: $0, light: light, material: material) }
        indices += [base, base + 1, base + 2, base, base + 2, base + 3]
    }

    func mesh() -> Mesh {
        Mesh(vertices: vertices, indices: indices)
    }
}

/// Hand-built scenes for the caster tests. Positions passed in are in the room's own plan
/// coordinates or in scene plan coordinates, as each function's name says.
struct CasterTestWorld {
    /// One-metre rooms: the doorway is 0.7 m wide and the eye stands at the room centre.
    static let layout = RoomLayout(roomSize: 1)
    /// Height of the eye and of the marker boxes, in metres.
    static let eyeHeight: Float = 0.5
    /// Height of the walls in the shell, in metres. Taller than the eye, so rays at eye height meet them.
    static let wallHeight: Float = 2
    /// Half the side of a marker box, in metres.
    static let markerHalfSize: Float = 0.05
    /// Baked light of each wall. Distinct values let a test tell the walls apart.
    static let wallLight: [Edge: Float] = [.east: 1.0, .north: 0.75, .west: 0.5, .south: 0.25]
    static let floorLight: Float = 0.6
    /// Marker boxes are fully lit, so their colour is the palette colour alone.
    static let markerLight: Float = 1.0
    /// One colour per material, all different, so a test can tell which material it hit.
    static let palette = Palette(colours: Material.allCases.map { SIMD3<Float>(Float($0.rawValue) / 10 + 0.05, 0.4, 0.6) })
    /// Fog from 0.5 m to 3 m, so distances in the tests land on a visible mix.
    static let fog = Fog(colour: SIMD3<Float>(0.8, 0.8, 0.8), start: 0.5, end: 3)
    /// Fog that starts so far away that a test sees no fog at all in its range.
    static let clearFog = Fog(colour: SIMD3<Float>(0.8, 0.8, 0.8), start: 10, end: 20)

    private(set) var meshes: [MeshKey: Mesh] = [:]
    private(set) var items: [DrawItem] = []

    var meshSource: CasterTestMeshes {
        CasterTestMeshes(meshes: meshes)
    }

    /// The plan point (x, y) at a 3D height, using the scene's convention: plan y is minus 3D z.
    static func point(_ plan: Vec2, height: Float) -> SIMD3<Float> {
        SIMD3(Float(plan.x), height, Float(-plan.y))
    }

    /// A room's shell: four walls, each two stubs that leave the doorway open, and a floor.
    /// Built in the room's own coordinates.
    static func shellMesh() -> Mesh {
        var builder = CasterTestMeshBuilder()
        let half = layout.halfRoom
        let doorway = layout.halfDoorway
        for edge in Edge.allCases {
            let outward = edge.direction * half
            let along = edge.rotated(byQuarterTurns: 1).direction
            for side in [1.0, -1.0] {
                let near = outward + along * (side * doorway)
                let far = outward + along * (side * half)
                builder.quad([point(near, height: 0), point(far, height: 0),
                              point(far, height: wallHeight), point(near, height: wallHeight)],
                             light: wallLight[edge]!, material: .wall)
            }
        }
        let corners = [Vec2(-half, -half), Vec2(half, -half), Vec2(half, half), Vec2(-half, half)]
        builder.quad(corners.map { point($0, height: 0) }, light: floorLight, material: .floor)
        return builder.mesh()
    }

    /// A marker box centred on `centre` (room coordinates) at eye height.
    static func markerMesh(centre: Vec2, material: Material) -> Mesh {
        let middle = point(centre, height: eyeHeight)
        func corner(_ index: Int) -> SIMD3<Float> {
            // Bits 0, 1 and 2 of the index select the low or high side on x, y and z.
            let sx: Float = (index & 1) == 0 ? -1 : 1
            let sy: Float = (index & 2) == 0 ? -1 : 1
            let sz: Float = (index & 4) == 0 ? -1 : 1
            return middle + SIMD3(sx, sy, sz) * markerHalfSize
        }
        let faces = [[0, 1, 3, 2], [4, 5, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3], [0, 4, 5, 1], [2, 6, 7, 3]]
        var builder = CasterTestMeshBuilder()
        for face in faces {
            builder.quad(face.map(corner), light: markerLight, material: material)
        }
        return builder.mesh()
    }

    /// Adds the shell of a room, drawn in `placement`.
    mutating func addShell(room: RoomID, placement: Placement) {
        let key = MeshKey("shell")
        meshes[key] = CasterTestWorld.shellMesh()
        items.append(item(key, room: room, placement: placement))
    }

    /// Adds a marker box at `local` in the room's own coordinates, drawn in `placement`.
    /// Its scene position is `placement.apply(local)`.
    mutating func addMarker(local: Vec2, room: RoomID, placement: Placement, material: Material = .object) {
        let key = MeshKey("marker\(items.count)")
        meshes[key] = CasterTestWorld.markerMesh(centre: local, material: material)
        items.append(item(key, room: room, placement: placement))
    }

    private func item(_ key: MeshKey, room: RoomID, placement: Placement) -> DrawItem {
        DrawItem(mesh: key, model: Mat4(placement), clip: nil, mirrored: placement.transform.mirrored,
                 palette: CasterTestWorld.palette, room: room, placement: placement)
    }

    /// A frame with the eye in room 0 at the identity placement, looking along `forward`.
    func frame(eye: SIMD3<Float>, forward: SIMD3<Float>, fog: Fog) -> FrameScene {
        FrameScene(items: items, camera: CasterTestWorld.camera(eye: eye, forward: forward), fog: fog,
                   eyeRoom: RoomID(0), eyePlacement: .identity, layout: CasterTestWorld.layout)
    }

    /// A pinhole camera at `eye` looking along `forward`, with up as +y. The vertical field of
    /// view is 90 degrees, so that rays at the edge of the frame pass the wall stubs, not only the doorway.
    static func camera(eye: SIMD3<Float>, forward: SIMD3<Float>) -> Camera {
        let length = (forward.x * forward.x + forward.y * forward.y + forward.z * forward.z).squareRoot()
        let f = forward / length
        let up = SIMD3<Float>(0, 1, 0)
        let r = cross(f, up)
        let r0 = r / (r.x * r.x + r.y * r.y + r.z * r.z).squareRoot()
        let u = cross(r0, f)
        // Rows of the rotation are the camera's right, up and backward axes.
        let rotation = Mat4(columns: SIMD4(r0.x, u.x, -f.x, 0), SIMD4(r0.y, u.y, -f.y, 0),
                            SIMD4(r0.z, u.z, -f.z, 0), SIMD4(0, 0, 0, 1))
        return Camera(eye: eye, view: rotation * Mat4.translation(-eye),
                      projection: .perspective(verticalFieldOfView: Float.pi / 2, aspect: 1, near: 0.01, far: 100))
    }

    /// The NDC position at which a pixel's ray passes through a scene point.
    static func ndc(of point: SIMD3<Float>, camera: Camera) -> (x: Float, y: Float) {
        let viewProjection = camera.projection * camera.view
        let homogeneous = SIMD4<Float>(point.x, point.y, point.z, 1)
        let clip = viewProjection * homogeneous
        return (clip.x / clip.w, clip.y / clip.w)
    }

    /// The colour a lit surface shows at `distance` through fog, worked out from the fog rule:
    /// the fraction of fog rises linearly from `start` to `end` and is clamped to 0...1.
    static func expected(_ lit: SIMD3<Float>, distance: Float, fog: Fog) -> SIMD3<Float> {
        let fraction = min(max((distance - fog.start) / (fog.end - fog.start), 0), 1)
        return lit * (1 - fraction) + fog.colour * fraction
    }

    private static func cross(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> SIMD3<Float> {
        SIMD3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
    }
}

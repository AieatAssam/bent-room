import BentWorld

/// One plan-view instance: a room drawn at a placement. An item is drawn only into the
/// instance it belongs to, and only rays that walk through that instance can meet it.
struct CasterInstance: Hashable {
    let room: RoomID
    let placement: Placement
}

/// Where a plan ray leaves a room's square.
struct CasterExit {
    let edge: Edge
    /// The ray parameter (distance in metres) at which the ray leaves.
    let distance: Double
    /// The exit point's position along that side: y for east and west sides, x for north and south.
    let along: Double
}

/// The side of a square of half-width `halfRoom` that a plan ray leaves through, or nil when
/// the heading is zero (a vertical 3D ray never leaves). Only sides the ray moves towards are
/// considered; for a convex square the nearest of them is the exit.
func casterExit(from origin: Vec2, heading: Vec2, halfRoom: Double) -> CasterExit? {
    var sides: [(edge: Edge, distance: Double)] = []
    if heading.x > 0 { sides.append((.east, (halfRoom - origin.x) / heading.x)) }
    if heading.x < 0 { sides.append((.west, (-halfRoom - origin.x) / heading.x)) }
    if heading.y > 0 { sides.append((.north, (halfRoom - origin.y) / heading.y)) }
    if heading.y < 0 { sides.append((.south, (-halfRoom - origin.y) / heading.y)) }
    guard let side = sides.min(by: { $0.distance < $1.distance }) else { return nil }
    let hit = origin + heading * side.distance
    let along = (side.edge == .east || side.edge == .west) ? hit.y : hit.x
    return CasterExit(edge: side.edge, distance: side.distance, along: along)
}

/// A frame prepared for ray casting: each mesh fetched and boxed once, and the items grouped
/// by the instance they draw into.
struct CasterScene {
    let eye: SIMD3<Float>
    let eyeRoom: RoomID
    let eyePlacement: Placement
    let layout: RoomLayout
    let fog: Fog
    /// Clip space back to scene coordinates, used to turn a pixel into a ray.
    let clipToScene: Mat4
    let graph: any RoomGraph
    let depthLimit: Int
    let instances: [CasterInstance: [CasterItem]]

    init(_ scene: FrameScene, meshes: any MeshSource, graph: any RoomGraph, depthLimit: Int) {
        var cache: [MeshKey: CasterMesh] = [:]
        var instances: [CasterInstance: [CasterItem]] = [:]
        for item in scene.items {
            let mesh: CasterMesh
            if let cached = cache[item.mesh] {
                mesh = cached
            } else {
                mesh = CasterMesh(meshes.mesh(for: item.mesh))
                cache[item.mesh] = mesh
            }
            // A mesh with no triangles has nothing a ray can meet.
            guard !mesh.groups.isEmpty else { continue }
            instances[CasterInstance(room: item.room, placement: item.placement), default: []]
                .append(CasterItem(item, mesh: mesh))
        }

        self.eye = scene.camera.eye
        self.eyeRoom = scene.eyeRoom
        self.eyePlacement = scene.eyePlacement
        self.layout = scene.layout
        self.fog = scene.fog
        self.clipToScene = (scene.camera.projection * scene.camera.view).inverse
        self.graph = graph
        self.depthLimit = depthLimit
        self.instances = instances
    }

    /// The linear colour of the pixel at this NDC position (x right, y up, both in -1...1).
    func colour(ndcX: Float, ndcY: Float) -> SIMD3<Float> {
        // The far end of the pixel's ray, at NDC depth 1. The ray starts at the eye, ignoring the near plane.
        let far = clipToScene * SIMD4(ndcX, ndcY, 1, 1)
        let farPoint = SIMD3(far.x, far.y, far.z) / far.w
        let direction = casterNormalize(farPoint - eye)
        return trace(CasterRay(origin: eye, direction: direction))
    }

    /// Follows a ray room by room through open doorways and returns its linear colour.
    private func trace(_ ray: CasterRay) -> SIMD3<Float> {
        // The plan projection of the ray. Plan (x, y) is 3D (x, height, -y), so plan y is minus 3D z.
        let planOrigin = Vec2(Double(ray.origin.x), -Double(ray.origin.z))
        let planHeading = Vec2(Double(ray.direction.x), -Double(ray.direction.z))
        var room = eyeRoom
        var placement = eyePlacement
        // The ray parameter at which it entered the current room. Zero in the eye's room.
        var entry = 0.0
        var depth = 0
        while true {
            // 1. Where the ray's plan projection leaves this room's square. Work in the room's own
            // plan coordinates: undo the placement's offset, then its symmetry.
            let intoRoom = placement.transform.inverse
            let leave = casterExit(from: intoRoom.apply(planOrigin - placement.offset),
                                   heading: intoRoom.apply(planHeading),
                                   halfRoom: layout.halfRoom)

            // 2. The nearest item of this instance that the ray meets while it is in this room.
            // The window is widened by a little, because geometry lies on the room boundary.
            let tMin = Float(entry) - CasterConstants.boundaryEpsilon
            let tMax = Float(leave?.distance ?? .infinity) + CasterConstants.boundaryEpsilon
            var nearest: CasterHit?
            for item in instances[CasterInstance(room: room, placement: placement)] ?? [] {
                if let hit = item.nearestHit(of: ray, tMin: tMin, tMax: nearest?.distance ?? tMax) {
                    nearest = hit
                }
            }
            if let nearest {
                // Fog is measured in plan view, so only the horizontal part of the path counts.
                let horizontal = (ray.direction.x * ray.direction.x + ray.direction.z * ray.direction.z).squareRoot()
                let amount = fog.amount(atDistance: nearest.distance * horizontal)
                return nearest.colour + (fog.colour - nearest.colour) * amount
            }

            // 3. Nothing hit. Carry on through the doorway only if the ray leaves through an
            // open one, strictly inside the opening, and the depth limit allows another room.
            guard let leave, abs(leave.along) < layout.halfDoorway, depth < depthLimit,
                  let join = graph.neighbour(of: room, through: leave.edge) else {
                return fog.colour
            }
            placement = placement.stepped(through: leave.edge, join: join, roomSize: layout.roomSize)
            room = join.room
            entry = leave.distance
            depth += 1
        }
    }
}

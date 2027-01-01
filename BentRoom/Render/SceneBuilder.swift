import BentWorld
import Foundation

/// Something drawn inside a room in addition to the room itself: a lantern, a key,
/// the player's figure. It appears in every visible copy of its room.
public struct Prop: Hashable, Sendable {
    public var mesh: MeshKey
    public var room: RoomID
    /// Mesh coordinates to the room's own 3D coordinates.
    public var transform: Mat4
    /// Which copies of the room it is drawn in.
    public var shown: Shown

    public enum Shown: Hashable, Sendable {
        case inEveryCopy
        /// For things that stand where the player is, such as their own figure.
        case notInEyeRoom
        /// For marks that only mean something from where the player stands.
        case onlyInEyeRoom
    }

    public init(mesh: MeshKey, room: RoomID, transform: Mat4, shown: Shown = .inEveryCopy) {
        self.mesh = mesh
        self.room = room
        self.transform = transform
        self.shown = shown
    }
}

/// What the scene builder needs to know about one moment of play.
///
/// Scene coordinates are the physical cell the player is in, centred on that cell:
/// walls, doorways and pillars are in the same place whatever room fills the cell.
public struct SceneInput: Sendable {
    public var graph: any RoomGraph
    public var state: PlayerState
    public var grid: PlayGrid
    public var layout: RoomLayout
    /// One look per room, indexed by `RoomID.index`.
    public var looks: [RoomLook]
    public var props: [Prop]
    /// Camera coordinates (looking down −z, y up) to scene coordinates.
    public var cameraToScene: Mat4
    public var projection: Mat4
    public var depthLimit: Int
    /// Leaves out room instances that the camera cannot see (see `SceneBuilder.viewFan`). On by
    /// default; tests turn it off to compare pictures with and without it.
    public var cullsOutsideView: Bool

    public init(graph: any RoomGraph, state: PlayerState, grid: PlayGrid, layout: RoomLayout,
                looks: [RoomLook], props: [Prop] = [], cameraToScene: Mat4, projection: Mat4,
                depthLimit: Int = Visibility.defaultDepthLimit, cullsOutsideView: Bool = true) {
        self.graph = graph
        self.state = state
        self.grid = grid
        self.layout = layout
        self.looks = looks
        self.props = props
        self.cameraToScene = cameraToScene
        self.projection = projection
        self.depthLimit = depthLimit
        self.cullsOutsideView = cullsOutsideView
    }
}

/// Turns the player's state and camera into the list of things to draw.
public enum SceneBuilder {
    /// Paper white, in linear RGB: the colour of the fog and of anything not drawn.
    public static let fogColour = SIMD3<Float>(0.86, 0.83, 0.76)
    /// Fog starts two rooms away, so the room the player is in and the room through the nearest
    /// doorway stay crisp, and the rooms beyond fade in.
    public static let fogStartInRooms = 2.0
    /// Fog is solid by 2.9 rooms. With the depth limit of 5 doorways (`Visibility.defaultDepthLimit`),
    /// the nearest place where drawing stops was measured at 3.06 rooms from the eye (see
    /// `SceneBuilderTests.testFogHidesTheDepthCutOffInEveryLevel`), so nothing is seen to end.
    public static let fogEndInRooms = 2.9
    /// How far each side of the camera's horizontal field of view is widened when culling, 5 degrees.
    /// It covers rounding in the projection and any doorway that just reaches the edge of the frame.
    public static let cullingMarginRadians = 5 * Double.pi / 180
    /// Culling is off when the camera looks more steeply up or down than this, 60 degrees. Beyond it a
    /// plan-view fan is not a sound bound on what the frame shows.
    public static let cullingPitchLimit = 60 * Double.pi / 180
    /// How far, in metres, a room's props and railings may stand past its square, 0.2 m. Culling uses
    /// the square widened by this, so that nothing drawn in a room is cut off outside its bound.
    public static let footprintMargin = 0.2

    public static func fog(for layout: RoomLayout) -> Fog {
        Fog(colour: fogColour,
            start: Float(fogStartInRooms * layout.roomSize),
            end: Float(fogEndInRooms * layout.roomSize))
    }

    public static func scene(_ input: SceneInput) -> FrameScene {
        let eye3 = input.cameraToScene.transformPoint(SIMD3(0, 0, 0))
        let eyeScene = Vec2(Double(eye3.x), Double(-eye3.z))
        // Visibility works in the eye room's own coordinates; the pose takes those to the scene.
        let pose = input.state.pose
        let eyeInRoom = pose.inverse.apply(eyeScene)
        let visible = Visibility.visibleRooms(from: eyeInRoom, in: input.state.room, graph: input.graph,
                                              layout: input.layout, depthLimit: input.depthLimit)
        let fan = input.cullsOutsideView ? viewFan(cameraToScene: input.cameraToScene, projection: input.projection) : nil
        let halfRoom = input.layout.halfRoom
        var items: [DrawItem] = []
        for instance in visible {
            let placement = Placement(transform: pose.composed(with: instance.placement.transform),
                                      offset: pose.apply(instance.placement.offset))
            // The eye's own room is never culled: it is where the camera stands.
            if instance.depth > 0, let fan,
               !isSeen(centre: placement.offset, halfSize: halfRoom, eye: eyeScene,
                       wedge: scenePlanWedge(instance.wedge, pose: pose), fan: fan) {
                continue
            }
            let clip = instance.wedge.clipNormals.map { normals in
                WedgeClip(planNormal(pose.apply(normals.0)), planNormal(pose.apply(normals.1)))
            }
            let look = input.looks[instance.room.index]
            let model = Mat4(placement)
            func add(_ mesh: MeshKey, _ matrix: Mat4, mirrored: Bool) {
                items.append(DrawItem(mesh: mesh, model: matrix, clip: clip, mirrored: mirrored,
                                      palette: look.palette, room: instance.room, placement: placement))
            }
            let mirrored = placement.transform.mirrored
            add(StandardMeshes.roomKey(look.object), model, mirrored: mirrored)
            add(StandardMeshes.signKey(look.glyph), model, mirrored: mirrored)

            // Shut doors, on the room's own sides. The door mesh is built for the east side.
            for edge in Edge.allCases where input.graph.neighbour(of: instance.room, through: edge) == nil {
                add(StandardMeshes.doorKey, model * .rotationY(quarterTurns(edge)), mirrored: mirrored)
            }

            // Railings, on the physical sides that lead out of the play area. They belong
            // to the floor, not to the room, so they are placed in scene directions.
            let cell = cellOffset(of: placement, layout: input.layout, from: input.state.cell)
            if input.grid.contains(cell) {
                for edge in Edge.allCases where !input.grid.contains(cell.stepped(edge)) {
                    // A shut door on this side of the room stands in the same plane as the railing,
                    // so the door takes its place. The railing's scene side is the room's own side
                    // once mapped through the placement's inverse.
                    if input.graph.neighbour(of: instance.room, through: placement.transform.inverse.apply(edge)) == nil {
                        continue
                    }
                    let offset = SIMD3(Float(placement.offset.x), 0, Float(-placement.offset.y))
                    add(StandardMeshes.railingKey, .translation(offset) * .rotationY(quarterTurns(edge)),
                        mirrored: false)
                }
            }

            for prop in input.props where prop.room == instance.room {
                switch prop.shown {
                case .inEveryCopy: break
                case .notInEyeRoom: if instance.depth == 0 { continue }
                case .onlyInEyeRoom: if instance.depth != 0 { continue }
                }
                add(prop.mesh, model * prop.transform, mirrored: mirrored)
            }
        }
        return FrameScene(items: items,
                          camera: Camera(eye: eye3, view: input.cameraToScene.inverse, projection: input.projection),
                          fog: fog(for: input.layout),
                          eyeRoom: input.state.room,
                          eyePlacement: Placement(transform: pose, offset: .zero),
                          layout: input.layout)
    }

    /// The plan-view directions, from the eye, in which the camera can see anything: its horizontal
    /// field of view, from the projection, widened by `cullingMarginRadians` on each side. The fan is
    /// taken over the four corners of the frustum's cross-section, which is exact for a plan-view
    /// sector while every corner looks forward. Nil, meaning no culling, when the camera looks more
    /// steeply up or down than `cullingPitchLimit`, or when the fan would reach 180 degrees.
    /// A steeper pitch widens the fan, so the bound holds at any pitch within the limit.
    public static func viewFan(cameraToScene: Mat4, projection: Mat4) -> Wedge? {
        let origin = cameraToScene.transformPoint(SIMD3(0, 0, 0))
        let right = cameraToScene.transformPoint(SIMD3(1, 0, 0)) - origin
        let up = cameraToScene.transformPoint(SIMD3(0, 1, 0)) - origin
        let forward = cameraToScene.transformPoint(SIMD3(0, 0, -1)) - origin
        let forwardLength = Double(forward.x * forward.x + forward.y * forward.y + forward.z * forward.z).squareRoot()
        guard abs(Double(forward.y)) / forwardLength <= sin(cullingPitchLimit) else { return nil }

        // A projection maps a camera direction (x, y, -1) to NDC (x / tanX, y / tanY), so the
        // frustum's corners are at x = ±tanX and y = ±tanY on the plane one unit ahead.
        let tanX = Double(1 / projection.columns[0].x)
        let tanY = Double(1 / projection.columns[1].y)
        var corners: [Vec2] = []
        for sx in [-1.0, 1.0] {
            for sy in [-1.0, 1.0] {
                let direction = forward + right * Float(sx * tanX) + up * Float(sy * tanY)
                let plan = planVector(direction)
                // A corner at or behind the eye's plan heading means the frustum wraps round; no fan.
                guard plan.dot(planVector(forward)) > 0 else { return nil }
                corners.append(plan)
            }
        }
        guard let span = angularSpan(of: corners) else { return nil }
        let widenedRight = rotated(span.right, byRadians: -cullingMarginRadians)
        let widenedLeft = rotated(span.left, byRadians: cullingMarginRadians)
        guard widenedRight.cross(widenedLeft) > 0 else { return nil }
        return .sector(right: widenedRight, left: widenedLeft)
    }

    /// Whether a room instance drawn over the square of half-width `halfSize` centred on `centre`
    /// can be seen: some part of the square lies in both its own `wedge` and the camera's `fan`.
    /// The square is widened by `footprintMargin`, for props and railings that stand past it.
    /// Conservative: where the geometry is unclear, the instance counts as seen.
    static func isSeen(centre: Vec2, halfSize: Double, eye: Vec2, wedge: Wedge, fan: Wedge) -> Bool {
        let reach = halfSize + footprintMargin
        // An eye inside the square (a room that shares the eye's place in the plan) sees it all around.
        if abs(eye.x - centre.x) <= reach && abs(eye.y - centre.y) <= reach { return true }
        let corners = [Vec2(-reach, -reach), Vec2(reach, -reach), Vec2(reach, reach), Vec2(-reach, reach)]
            .map { centre + $0 - eye }
        guard let span = angularSpan(of: corners) else { return true }
        guard let inWedge = Wedge.sector(right: span.right, left: span.left).intersection(wedge) else { return false }
        return inWedge.intersection(fan) != nil
    }

    /// The two edges of the narrowest sector, under 180 degrees, that holds every direction. Nil if
    /// there is none, which is the case when the directions surround the eye.
    static func angularSpan(of directions: [Vec2]) -> (right: Vec2, left: Vec2)? {
        guard let right = directions.first(where: { candidate in directions.allSatisfy { candidate.cross($0) >= 0 } }),
              let left = directions.first(where: { candidate in directions.allSatisfy { $0.cross(candidate) >= 0 } }),
              right.cross(left) > 0 else {
            return nil
        }
        return (right, left)
    }

    /// A wedge of the eye room's plan coordinates, carried into the scene by the pose. A mirroring
    /// pose turns the sector over, so its two edges swap to keep the sector anticlockwise from `right`.
    static func scenePlanWedge(_ wedge: Wedge, pose: D4) -> Wedge {
        guard case let .sector(right, left) = wedge else { return .full }
        let sceneRight = pose.apply(right)
        let sceneLeft = pose.apply(left)
        return sceneRight.cross(sceneLeft) > 0
            ? .sector(right: sceneRight, left: sceneLeft)
            : .sector(right: sceneLeft, left: sceneRight)
    }

    /// A scene direction as a plan-view vector: plan y is minus 3D z.
    private static func planVector(_ d: SIMD3<Float>) -> Vec2 {
        Vec2(Double(d.x), -Double(d.z))
    }

    private static func rotated(_ v: Vec2, byRadians angle: Double) -> Vec2 {
        Vec2(v.x * cos(angle) - v.y * sin(angle), v.x * sin(angle) + v.y * cos(angle))
    }

    /// The physical cell an instance is drawn over, counted from the player's cell.
    static func cellOffset(of placement: Placement, layout: RoomLayout, from cell: GridCell) -> GridCell {
        GridCell(x: cell.x + Int((placement.offset.x / layout.roomSize).rounded()),
                 y: cell.y + Int((placement.offset.y / layout.roomSize).rounded()))
    }

    private static func planNormal(_ n: Vec2) -> SIMD3<Float> {
        SIMD3(Float(n.x), 0, Float(-n.y))
    }

    private static func quarterTurns(_ edge: Edge) -> Float {
        Float(edge.rawValue) * (Float.pi / 2)
    }
}

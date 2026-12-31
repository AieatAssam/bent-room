import BentWorld

/// Something drawn inside a room in addition to the room itself: a lantern, a key,
/// the player's figure. It appears in every visible copy of its room.
public struct Prop: Hashable, Sendable {
    public var mesh: MeshKey
    public var room: RoomID
    /// Mesh coordinates to the room's own 3D coordinates.
    public var transform: Mat4
    /// True for things that stand where the player is, such as their own figure: they
    /// are left out of the copy of the room the eye is in.
    public var hiddenInEyeRoom: Bool

    public init(mesh: MeshKey, room: RoomID, transform: Mat4, hiddenInEyeRoom: Bool = false) {
        self.mesh = mesh
        self.room = room
        self.transform = transform
        self.hiddenInEyeRoom = hiddenInEyeRoom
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

    public init(graph: any RoomGraph, state: PlayerState, grid: PlayGrid, layout: RoomLayout,
                looks: [RoomLook], props: [Prop] = [], cameraToScene: Mat4, projection: Mat4,
                depthLimit: Int = Visibility.defaultDepthLimit) {
        self.graph = graph
        self.state = state
        self.grid = grid
        self.layout = layout
        self.looks = looks
        self.props = props
        self.cameraToScene = cameraToScene
        self.projection = projection
        self.depthLimit = depthLimit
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
    /// `SceneBuilderTests.testFogHidesTheDepthCutOff`), so nothing is seen to end.
    public static let fogEndInRooms = 2.9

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
        var items: [DrawItem] = []
        for instance in visible {
            let placement = Placement(transform: pose.composed(with: instance.placement.transform),
                                      offset: pose.apply(instance.placement.offset))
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
                    let offset = SIMD3(Float(placement.offset.x), 0, Float(-placement.offset.y))
                    add(StandardMeshes.railingKey, .translation(offset) * .rotationY(quarterTurns(edge)),
                        mirrored: false)
                }
            }

            for prop in input.props where prop.room == instance.room {
                if prop.hiddenInEyeRoom && instance.depth == 0 { continue }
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

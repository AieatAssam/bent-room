import BentWorld

/// Builds the shared meshes: one room structure per large object, one sign per glyph, and the
/// east door and railing (other sides are drawn by turning them).
public struct StandardMeshes: MeshSource {
    public let layout: RoomLayout

    public init(layout: RoomLayout) {
        self.layout = layout
    }

    public static func roomKey(_ object: ObjectKind) -> MeshKey {
        MeshKey("room.\(object)")
    }

    public static func signKey(_ glyph: Glyph) -> MeshKey {
        MeshKey("sign.\(glyph)")
    }

    public static let doorKey = MeshKey("door")
    public static let railingKey = MeshKey("railing")

    /// Builds the mesh for `key`. Room meshes are baked. Signs, the door and the railing are not.
    public func mesh(for key: MeshKey) -> Mesh {
        for object in ObjectKind.allCases where key == StandardMeshes.roomKey(object) {
            let boxes = RoomStructure.boxes(layout: layout, object: object)
            let baker = LightBaker(pieces: boxes.map(\.piece), layout: layout)
            return MeshBuilder.mesh(boxes: boxes, baker: baker)
        }
        for glyph in Glyph.allCases where key == StandardMeshes.signKey(glyph) {
            return SignMesh.mesh(glyph: glyph, layout: layout)
        }
        if key == StandardMeshes.doorKey { return DoorMesh.mesh(layout: layout) }
        if key == StandardMeshes.railingKey { return RailingMesh.mesh(layout: layout) }
        if let prop = PropMeshes.mesh(for: key) { return prop }
        preconditionFailure("StandardMeshes has no mesh named \"\(key.name)\"")
    }
}

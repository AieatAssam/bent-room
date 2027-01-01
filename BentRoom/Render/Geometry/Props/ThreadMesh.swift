import BentWorld

/// A strip of thread on the floor, one metre long, from the origin to (1, 0, 0). The level
/// scales it along x and turns it to join two points, so its length here is the unit length.
public enum ThreadMesh {
    /// Length of the strip, 1 m: the unit that the transform stretches.
    static let length: Float = 1
    /// Width of the strip, 1.5 cm: a thread-thin card strip that still reads from standing height.
    static let width: Float = 0.015
    /// Thickness of the strip: its top is `FloorLayers.threadTop`, 6 mm, over the chalk and the sign.
    static let thickness: Float = FloorLayers.threadTop

    /// The strip's boxes, all card (prop material).
    public static func pieces() -> [CardPiece] {
        [CardPiece(centre: SIMD3(length / 2, thickness / 2, 0),
                   halfSize: SIMD3(length / 2, thickness / 2, width / 2), material: .prop)]
    }

    /// The strip's mesh, with light from the normal alone.
    public static func mesh() -> Mesh {
        MeshBuilder.mesh(pieces: pieces(), baker: nil)
    }
}

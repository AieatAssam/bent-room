import Foundation

/// Turns card boxes into triangles, with light baked into each vertex.
public enum MeshBuilder {
    /// Largest side of one quad, 0.12 m: fine enough for soft shadow edges, coarse enough to bake quickly.
    public static let bakeSpacing: Float = 0.12
    /// How far a light sample is pulled in from a face's edge, 2 mm, so that an edge vertex is
    /// lit from its own face and not from the neighbouring piece it touches.
    public static let edgeMargin: Float = 0.002
    /// Light for an up-facing surface when there is no baker, 1.0: the lit top of the model.
    public static let upLight: Float = 1.0
    /// Light for a side-facing surface when there is no baker, 0.8: a little darker than the top.
    public static let sideLight: Float = 0.8
    /// Light for a down-facing surface when there is no baker, 0.6: the darkest of the three.
    public static let downLight: Float = 0.6

    /// The triangles of every face of every piece. Faces are not shared between pieces.
    /// With a nil `baker`, each vertex gets light from its normal alone.
    public static func mesh(pieces: [CardPiece], baker: LightBaker?,
                            spacing: Float = MeshBuilder.bakeSpacing) -> Mesh {
        var vertices: [MeshVertex] = []
        var indices: [UInt32] = []
        for piece in pieces {
            for face in piece.faces {
                appendFace(face, material: piece.material, baker: baker, spacing: spacing,
                           vertices: &vertices, indices: &indices)
            }
        }
        return Mesh(vertices: vertices, indices: indices)
    }

    private static func appendFace(_ face: CardFace, material: Material, baker: LightBaker?,
                                   spacing: Float, vertices: inout [MeshVertex], indices: inout [UInt32]) {
        let countU = max(1, Int((2 * face.halfU / spacing).rounded(.up)))
        let countV = max(1, Int((2 * face.halfV / spacing).rounded(.up)))
        let stepU = 2 * face.halfU / Float(countU)
        let stepV = 2 * face.halfV / Float(countV)
        let origin = face.centre - face.axisU * face.halfU - face.axisV * face.halfV
        let marginU = min(edgeMargin, face.halfU)
        let marginV = min(edgeMargin, face.halfV)
        let base = UInt32(vertices.count)

        for j in 0...countV {
            for i in 0...countU {
                let position = origin + face.axisU * (Float(i) * stepU) + face.axisV * (Float(j) * stepV)
                var lightPoint = position
                if i == 0 { lightPoint += face.axisU * marginU }
                if i == countU { lightPoint -= face.axisU * marginU }
                if j == 0 { lightPoint += face.axisV * marginV }
                if j == countV { lightPoint -= face.axisV * marginV }
                let light = baker?.light(at: lightPoint, normal: face.normal) ?? simpleLight(face.normal)
                vertices.append(MeshVertex(position: position, light: light, material: material))
            }
        }

        // Each quad is two triangles. (u, v) wound this way faces outwards along the normal.
        let row = UInt32(countU + 1)
        for j in 0..<countV {
            for i in 0..<countU {
                let a = base + UInt32(j) * row + UInt32(i)
                let b = a + 1
                let d = a + row
                let c = d + 1
                indices += [a, b, c, a, c, d]
            }
        }
    }

    /// Light from the normal alone, for meshes drawn without a baker.
    private static func simpleLight(_ normal: SIMD3<Float>) -> Float {
        if normal.y > 0.5 { return upLight }
        if normal.y < -0.5 { return downLight }
        return sideLight
    }
}

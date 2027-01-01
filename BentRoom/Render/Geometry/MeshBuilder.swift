import BentWorld
import Foundation

/// The sides of a box that can never be seen, so `MeshBuilder` leaves them out. The names are for
/// the box in its unturned frame, where plan north is +y, which is 3D −z (see `Mat4(placement)`).
/// A side may be hidden only when something else fills the space beyond it, or when the eye can never
/// be on that side of it (the underside of a floor, the top of a ceiling).
public struct HiddenFaces: OptionSet, Hashable, Sendable {
    public let rawValue: UInt8

    public init(rawValue: UInt8) {
        self.rawValue = rawValue
    }

    public static let top = HiddenFaces(rawValue: 1 << 0)
    public static let bottom = HiddenFaces(rawValue: 1 << 1)
    public static let east = HiddenFaces(rawValue: 1 << 2)
    public static let north = HiddenFaces(rawValue: 1 << 3)
    public static let west = HiddenFaces(rawValue: 1 << 4)
    public static let south = HiddenFaces(rawValue: 1 << 5)

    /// The plan-view side that faces `edge`.
    static func side(_ edge: Edge) -> HiddenFaces {
        switch edge {
        case .east: return .east
        case .north: return .north
        case .west: return .west
        case .south: return .south
        }
    }

    /// The same sides after the box is turned `quarterTurns` anticlockwise, seen from above.
    public func turned(by quarterTurns: Int) -> HiddenFaces {
        var result = intersection([.top, .bottom])
        for edge in Edge.allCases where contains(HiddenFaces.side(edge)) {
            result.insert(HiddenFaces.side(edge.rotated(byQuarterTurns: quarterTurns)))
        }
        return result
    }

    /// The side that a face with this outward normal belongs to, for an unturned box.
    static func side(normal: SIMD3<Float>) -> HiddenFaces {
        if normal.y > 0.5 { return .top }
        if normal.y < -0.5 { return .bottom }
        if normal.x > 0.5 { return .east }
        if normal.x < -0.5 { return .west }
        if normal.z < -0.5 { return .north }
        return .south
    }
}

/// A box to mesh, with the sides that are hidden. Only an unturned box (yaw 0) may hide sides,
/// because its sides are then named by the axes.
public struct MeshBox: Hashable, Sendable {
    public var piece: CardPiece
    public var hidden: HiddenFaces

    public init(_ piece: CardPiece, hidden: HiddenFaces = []) {
        precondition(hidden.isEmpty || piece.yaw == 0, "only an unturned box can hide faces")
        self.piece = piece
        self.hidden = hidden
    }
}

/// Turns card boxes into triangles, with light baked into each vertex.
public enum MeshBuilder {
    /// Largest side of one quad, 0.12 m: fine enough for soft shadow edges, coarse enough to bake quickly.
    public static let bakeSpacing: Float = 0.12
    /// Largest side of one quad on a face whose baked light is uniform, 0.24 m. Its light is one value,
    /// so a coarse grid shows the same picture with about a quarter of the vertices.
    public static let uniformSpacing: Float = 0.24
    /// The widest spread of baked light, 0.005 of full brightness, that still counts as uniform.
    /// Above this, a face keeps the fine grid, so its shading is not flattened.
    public static let uniformLightTolerance: Float = 0.005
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
    /// With a nil `baker`, each vertex gets light from its normal alone, and faces are never coarsened.
    public static func mesh(pieces: [CardPiece], baker: LightBaker?,
                            spacing: Float = MeshBuilder.bakeSpacing,
                            uniformSpacing: Float? = MeshBuilder.uniformSpacing) -> Mesh {
        mesh(boxes: pieces.map { MeshBox($0) }, baker: baker, spacing: spacing, uniformSpacing: uniformSpacing)
    }

    /// As `mesh(pieces:)`, but leaves out the hidden sides of each box. Pass a nil `uniformSpacing`
    /// to keep every face on the fine grid.
    public static func mesh(boxes: [MeshBox], baker: LightBaker?,
                            spacing: Float = MeshBuilder.bakeSpacing,
                            uniformSpacing: Float? = MeshBuilder.uniformSpacing) -> Mesh {
        var vertices: [MeshVertex] = []
        var indices: [UInt32] = []
        for box in boxes {
            for face in box.piece.faces where !box.hidden.contains(HiddenFaces.side(normal: face.normal)) {
                appendFace(face, material: box.piece.material, baker: baker, spacing: spacing,
                           uniformSpacing: uniformSpacing, vertices: &vertices, indices: &indices)
            }
        }
        return Mesh(vertices: vertices, indices: indices)
    }

    /// One face as a grid of quads. The light is sampled on the fine grid first. If the light is uniform
    /// across the face, the face is meshed on the coarse grid with its mean light.
    private static func appendFace(_ face: CardFace, material: Material, baker: LightBaker?, spacing: Float,
                                   uniformSpacing: Float?, vertices: inout [MeshVertex], indices: inout [UInt32]) {
        let fine = FaceGrid(face: face, spacing: spacing)
        guard let baker else {
            appendGrid(fine, material: material, light: { _, _ in simpleLight(face.normal) },
                       vertices: &vertices, indices: &indices)
            return
        }
        var sampled: [Float] = []
        sampled.reserveCapacity((fine.countU + 1) * (fine.countV + 1))
        for j in 0...fine.countV {
            for i in 0...fine.countU {
                sampled.append(baker.light(at: fine.lightPoint(i, j), normal: face.normal))
            }
        }
        if let uniformSpacing, let lowest = sampled.min(), let highest = sampled.max(),
           highest - lowest <= uniformLightTolerance {
            let mean = sampled.reduce(0, +) / Float(sampled.count)
            appendGrid(FaceGrid(face: face, spacing: uniformSpacing), material: material,
                       light: { _, _ in mean }, vertices: &vertices, indices: &indices)
            return
        }
        let columns = fine.countU + 1
        appendGrid(fine, material: material, light: { i, j in sampled[j * columns + i] },
                   vertices: &vertices, indices: &indices)
    }

    /// Adds the vertices and triangles of one grid. Each quad is two triangles.
    private static func appendGrid(_ grid: FaceGrid, material: Material, light: (Int, Int) -> Float,
                                   vertices: inout [MeshVertex], indices: inout [UInt32]) {
        let base = UInt32(vertices.count)
        for j in 0...grid.countV {
            for i in 0...grid.countU {
                vertices.append(MeshVertex(position: grid.position(i, j), light: light(i, j), material: material))
            }
        }
        // (u, v) wound this way faces outwards along the normal.
        let row = UInt32(grid.countU + 1)
        for j in 0..<grid.countV {
            for i in 0..<grid.countU {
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

/// The grid of vertices over one face, with at most `spacing` between neighbours.
private struct FaceGrid {
    let face: CardFace
    let countU: Int
    let countV: Int
    let stepU: Float
    let stepV: Float
    let origin: SIMD3<Float>

    init(face: CardFace, spacing: Float) {
        self.face = face
        countU = max(1, Int((2 * face.halfU / spacing).rounded(.up)))
        countV = max(1, Int((2 * face.halfV / spacing).rounded(.up)))
        stepU = 2 * face.halfU / Float(countU)
        stepV = 2 * face.halfV / Float(countV)
        origin = face.centre - face.axisU * face.halfU - face.axisV * face.halfV
    }

    func position(_ i: Int, _ j: Int) -> SIMD3<Float> {
        origin + face.axisU * (Float(i) * stepU) + face.axisV * (Float(j) * stepV)
    }

    /// Where the light at vertex (i, j) is sampled: the vertex, pulled in from the face's edges.
    func lightPoint(_ i: Int, _ j: Int) -> SIMD3<Float> {
        var point = position(i, j)
        let marginU = min(MeshBuilder.edgeMargin, face.halfU)
        let marginV = min(MeshBuilder.edgeMargin, face.halfV)
        if i == 0 { point += face.axisU * marginU }
        if i == countU { point -= face.axisU * marginU }
        if j == 0 { point += face.axisV * marginV }
        if j == countV { point -= face.axisV * marginV }
        return point
    }
}

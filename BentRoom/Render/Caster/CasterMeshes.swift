import BentWorld

/// Numbers the reference caster depends on. Each one says why it has its value.
enum CasterConstants {
    /// How far outside a room's stretch of ray a hit may lie and still count, in metres (rays
    /// are unit length, so ray parameters are metres). Walls, doorway frames and floors lie
    /// exactly on room boundaries, where a ray meets them at the very distance it enters or
    /// leaves a room, so rounding in Float can push such a hit a hair outside. 1e-4 m is far
    /// below anything visible and far above that rounding.
    static let boundaryEpsilon: Float = 1e-4
    /// Triangles per bounding box. Small enough that one missed box skips most of a large mesh;
    /// large enough that the boxes stay few.
    static let triangleGroupSize = 64
    /// A triangle whose determinant is smaller than this is treated as parallel to the ray,
    /// so it cannot be hit. For unit ray directions and edges of order 1 m, this is an angle
    /// of about 1e-9 radians.
    static let parallelEpsilon: Float = 1e-9
    /// sRGB encoding: below this linear value the curve is a straight line.
    static let srgbLinearLimit: Float = 0.0031308
    /// sRGB encoding: slope of the straight part of the curve.
    static let srgbLinearSlope: Float = 12.92
    /// sRGB encoding: scale of the power part of the curve.
    static let srgbPowerScale: Float = 1.055
    /// sRGB encoding: offset of the power part of the curve.
    static let srgbPowerOffset: Float = 0.055
    /// sRGB encoding: exponent of the power part of the curve, the inverse of 2.4.
    static let srgbExponent: Float = 1 / 2.4
    /// The largest value of an 8-bit colour channel.
    static let byteMax: Float = 255
}

/// A ray in some frame of coordinates. `direction` has unit length in scene coordinates,
/// so a parameter `t` is a distance in metres from the eye.
struct CasterRay {
    var origin: SIMD3<Float>
    var direction: SIMD3<Float>
}

/// An axis-aligned box.
struct CasterBox {
    var lower: SIMD3<Float>
    var upper: SIMD3<Float>

    static let empty = CasterBox(lower: SIMD3(repeating: .infinity), upper: SIMD3(repeating: -.infinity))

    /// The smallest box containing this box and `point`.
    func including(_ point: SIMD3<Float>) -> CasterBox {
        CasterBox(lower: pointwiseMin(lower, point), upper: pointwiseMax(upper, point))
    }

    /// Whether a ray can meet the box with parameter in `tMin...tMax` (the slab test). The box
    /// is grown by `boundaryEpsilon` so that flat pieces, which have no thickness on one axis,
    /// are not missed by rounding.
    func isMet(by ray: CasterRay, tMin: Float, tMax: Float) -> Bool {
        var near = tMin
        var far = tMax
        for axis in 0..<3 {
            let origin = ray.origin[axis]
            let direction = ray.direction[axis]
            let low = lower[axis] - CasterConstants.boundaryEpsilon
            let high = upper[axis] + CasterConstants.boundaryEpsilon
            if direction == 0 {
                // The ray runs parallel to these two faces: it is between them for every t or for none.
                if origin < low || origin > high { return false }
                continue
            }
            var slabEnter = (low - origin) / direction
            var slabLeave = (high - origin) / direction
            if slabEnter > slabLeave { swap(&slabEnter, &slabLeave) }
            near = max(near, slabEnter)
            far = min(far, slabLeave)
            if near > far { return false }
        }
        return true
    }
}

/// One triangle in its mesh's own coordinates, with the baked light at each corner.
struct CasterTriangle {
    let a: SIMD3<Float>
    let b: SIMD3<Float>
    let c: SIMD3<Float>
    let lightA: Float
    let lightB: Float
    let lightC: Float
    /// Taken from the first corner, as the brief specifies.
    let material: Material
}

/// A run of consecutive triangles of one mesh, with a box around them.
struct CasterGroup {
    let box: CasterBox
    let triangles: Range<Int>
}

/// A mesh prepared for ray casting: its triangles in order, grouped under boxes.
struct CasterMesh {
    let triangles: [CasterTriangle]
    let groups: [CasterGroup]
    /// A box around the whole mesh, in mesh coordinates.
    let box: CasterBox

    init(_ mesh: Mesh) {
        var triangles: [CasterTriangle] = []
        for t in 0..<(mesh.indices.count / 3) {
            let first = mesh.vertices[Int(mesh.indices[3 * t])]
            let second = mesh.vertices[Int(mesh.indices[3 * t + 1])]
            let third = mesh.vertices[Int(mesh.indices[3 * t + 2])]
            triangles.append(CasterTriangle(a: first.position, b: second.position, c: third.position,
                                            lightA: first.light, lightB: second.light, lightC: third.light,
                                            material: first.material))
        }

        var groups: [CasterGroup] = []
        var start = 0
        while start < triangles.count {
            let end = min(start + CasterConstants.triangleGroupSize, triangles.count)
            var box = CasterBox.empty
            for triangle in triangles[start..<end] {
                box = box.including(triangle.a).including(triangle.b).including(triangle.c)
            }
            groups.append(CasterGroup(box: box, triangles: start..<end))
            start = end
        }

        var whole = CasterBox.empty
        for group in groups {
            whole = whole.including(group.box.lower).including(group.box.upper)
        }
        self.triangles = triangles
        self.groups = groups
        self.box = whole
    }
}

/// The nearest surface a ray meets, with the colour it shows before fog.
struct CasterHit {
    /// Distance from the eye along the ray, in metres.
    let distance: Float
    /// Palette colour times the interpolated baked light, in linear RGB.
    let colour: SIMD3<Float>
}

/// One draw item, prepared for ray casting.
struct CasterItem {
    let mesh: CasterMesh
    let palette: Palette
    /// Scene coordinates to mesh coordinates: the inverse of the item's model. The model is
    /// rigid, so a ray keeps its parameter when it is moved into mesh coordinates.
    let sceneToMesh: Mat4

    init(_ item: DrawItem, mesh: CasterMesh) {
        self.mesh = mesh
        palette = item.palette
        sceneToMesh = item.model.inverse
    }

    /// The nearest triangle of this item met by `ray` with distance in `tMin...tMax`, or nil.
    func nearestHit(of ray: CasterRay, tMin: Float, tMax: Float) -> CasterHit? {
        let direction = sceneToMesh * SIMD4(ray.direction.x, ray.direction.y, ray.direction.z, 0)
        let local = CasterRay(origin: sceneToMesh.transformPoint(ray.origin),
                              direction: SIMD3(direction.x, direction.y, direction.z))
        guard mesh.box.isMet(by: local, tMin: tMin, tMax: tMax) else { return nil }

        var best: CasterHit?
        var farthest = tMax
        for group in mesh.groups where group.box.isMet(by: local, tMin: tMin, tMax: farthest) {
            for triangle in mesh.triangles[group.triangles] {
                guard let hit = casterIntersect(local, triangle),
                      hit.distance >= tMin, hit.distance <= farthest else { continue }
                // Barycentric weights: a for the first corner, u for the second, v for the third.
                let light = (1 - hit.u - hit.v) * triangle.lightA + hit.u * triangle.lightB + hit.v * triangle.lightC
                best = CasterHit(distance: hit.distance, colour: palette[triangle.material] * light)
                farthest = hit.distance
            }
        }
        return best
    }
}

/// Dot product of two 3D vectors.
func casterDot(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Float {
    a.x * b.x + a.y * b.y + a.z * b.z
}

/// Cross product of two 3D vectors.
func casterCross(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> SIMD3<Float> {
    SIMD3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
}

/// A vector scaled to unit length.
func casterNormalize(_ v: SIMD3<Float>) -> SIMD3<Float> {
    v / casterDot(v, v).squareRoot()
}

/// Moller-Trumbore ray-triangle intersection, with no culling of back faces. Returns the ray
/// parameter and the barycentric weights `u` (second corner) and `v` (third corner), or nil.
func casterIntersect(_ ray: CasterRay, _ triangle: CasterTriangle) -> (distance: Float, u: Float, v: Float)? {
    let edgeB = triangle.b - triangle.a
    let edgeC = triangle.c - triangle.a
    let p = casterCross(ray.direction, edgeC)
    let determinant = casterDot(edgeB, p)
    if abs(determinant) < CasterConstants.parallelEpsilon { return nil }
    let inverse = 1 / determinant
    let s = ray.origin - triangle.a
    let u = casterDot(s, p) * inverse
    if u < 0 || u > 1 { return nil }
    let q = casterCross(s, edgeB)
    let v = casterDot(ray.direction, q) * inverse
    if v < 0 || u + v > 1 { return nil }
    return (casterDot(edgeC, q) * inverse, u, v)
}

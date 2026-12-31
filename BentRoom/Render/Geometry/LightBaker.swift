import BentWorld
import Foundation

/// Bakes light into a room on the CPU: one strong light through the skylight, plus soft
/// ambient shadow from how enclosed each point is. Everything is deterministic.
public struct LightBaker: Sendable {
    /// The share of light that does not come through the skylight, 0.35: rooms are never pitch
    /// black away from the sky, and corners still read as corners.
    public static let ambient: Float = 0.35
    /// How far a ray starts off its surface, 1 mm: enough that a surface does not shadow itself.
    public static let bias: Float = 0.001
    /// Openness only counts pieces nearer than this, 0.4 m: about the size of a corner's shade,
    /// so a point is darkened by the walls near it and not by the far side of the room.
    public static let occlusionReach: Float = 0.4
    /// Directions over the hemisphere for openness, 16: well spread, and cheap enough to bake
    /// a room in a debug build.
    public static let hemisphereSamples = 16
    /// Sample points across each side of the skylight, 4 (16 in all): soft shadow edges
    /// without making the bake slow.
    public static let skySamplesPerSide = 4

    private let occluders: [BoxFrame]
    private let skySamples: [SIMD3<Float>]
    private let hemisphere: [SIMD3<Float>]
    /// Scales the sky term so that a floor point under the skylight centre, in an empty room,
    /// receives the full direct share.
    private let directGain: Float

    public init(pieces: [CardPiece], layout: RoomLayout) {
        let occluders = pieces.map { BoxFrame($0) }
        let samples = RoomDimensions.skylightSamples(layout, perSide: LightBaker.skySamplesPerSide)
        let floorPoint = RoomDimensions.skylightCentreOnFloor(layout) + SIMD3(0, LightBaker.bias, 0)
        let reference = LightBaker.skyFraction(origin: floorPoint, normal: SIMD3(0, 1, 0),
                                               samples: samples, occluders: [])
        self.occluders = occluders
        self.skySamples = samples
        self.hemisphere = LightBaker.hemisphereDirections(count: LightBaker.hemisphereSamples)
        self.directGain = reference > 0 ? 1 / reference : 1
    }

    /// The baked light reaching `point` on a surface facing `normal`, from 0 (black) to 1.
    public func light(at point: SIMD3<Float>, normal: SIMD3<Float>) -> Float {
        let origin = point + normal * LightBaker.bias
        let openness = LightBaker.openness(origin: origin, normal: normal,
                                           hemisphere: hemisphere, occluders: occluders)
        let sky = LightBaker.skyFraction(origin: origin, normal: normal,
                                         samples: skySamples, occluders: occluders)
        let direct = (1 - LightBaker.ambient) * directGain * sky
        return min(max(LightBaker.ambient * openness + direct, 0), 1)
    }

    /// The share of the hemisphere above `normal` that is clear for `occlusionReach`.
    private static func openness(origin: SIMD3<Float>, normal: SIMD3<Float>,
                                 hemisphere: [SIMD3<Float>], occluders: [BoxFrame]) -> Float {
        let helper: SIMD3<Float> = abs(normal.y) < 0.9 ? SIMD3(0, 1, 0) : SIMD3(1, 0, 0)
        let tangent = CardMath.normalized(CardMath.cross(helper, normal))
        let bitangent = CardMath.cross(normal, tangent)
        var clear = 0
        for local in hemisphere {
            let direction = tangent * local.x + bitangent * local.y + normal * local.z
            if !occluders.contains(where: { frame in
                guard frame.mayReach(origin: origin, reach: occlusionReach) else { return false }
                guard let t = frame.hit(origin: origin, direction: direction) else { return false }
                return t < occlusionReach
            }) {
                clear += 1
            }
        }
        return Float(clear) / Float(hemisphere.count)
    }

    /// The average over `samples` of max(0, cos) to each sample point, counting only
    /// samples that no piece shadows from `origin`.
    private static func skyFraction(origin: SIMD3<Float>, normal: SIMD3<Float>,
                                    samples: [SIMD3<Float>], occluders: [BoxFrame]) -> Float {
        var total: Float = 0
        for sample in samples {
            let offset = sample - origin
            let cosine = CardMath.dot(normal, offset) / CardMath.length(offset)
            guard cosine > 0 else { continue }
            // t runs from 0 at the origin to 1 at the sample. Stop just short of 1 so that the
            // opening itself does not count as an occluder.
            let shadowed = occluders.contains { frame in
                guard let t = frame.hit(origin: origin, direction: offset) else { return false }
                return t < 0.9999
            }
            if !shadowed { total += cosine }
        }
        return total / Float(samples.count)
    }

    /// Directions spread evenly over the upper hemisphere (z is up), by equal-area strata
    /// with the azimuth turned by the golden angle. Fixed, so the bake is repeatable.
    private static func hemisphereDirections(count: Int) -> [SIMD3<Float>] {
        let goldenAngle: Float = 2.399_963
        return (0..<count).map { i in
            let z = (Float(i) + 0.5) / Float(count)
            let r = (1 - z * z).squareRoot()
            let phi = Float(i) * goldenAngle
            return SIMD3(r * Float(cos(Double(phi))), r * Float(sin(Double(phi))), z)
        }
    }
}

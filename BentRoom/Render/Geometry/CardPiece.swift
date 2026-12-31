/// One box of card: the shape every room and prop is built from.
///
/// The box spans `halfSize` either side of `centre` along its own axes. Those axes are turned
/// by `yaw` about the vertical axis, anticlockwise seen from above. Its local y axis is vertical.
public struct CardPiece: Hashable, Sendable {
    public var centre: SIMD3<Float>
    public var halfSize: SIMD3<Float>
    /// Radians about the vertical axis, anticlockwise seen from above.
    public var yaw: Float
    public var material: Material

    public init(centre: SIMD3<Float>, halfSize: SIMD3<Float>, yaw: Float = 0, material: Material) {
        self.centre = centre
        self.halfSize = halfSize
        self.yaw = yaw
        self.material = material
    }

    /// The eight corners, in world coordinates.
    public var corners: [SIMD3<Float>] {
        var result: [SIMD3<Float>] = []
        for sx in [Float(-1), 1] {
            for sy in [Float(-1), 1] {
                for sz in [Float(-1), 1] {
                    result.append(worldPoint(SIMD3(sx, sy, sz) * halfSize))
                }
            }
        }
        return result
    }

    /// The six faces, each with its outward normal. Each face's `axisU` and `axisV` satisfy
    /// `axisU` × `axisV` = `normal`, so a grid wound (u, v) faces outwards.
    public var faces: [CardFace] {
        let unit: [SIMD3<Float>] = [SIMD3(1, 0, 0), SIMD3(0, 1, 0), SIMD3(0, 0, 1)]
        var result: [CardFace] = []
        for k in 0..<3 {
            for sign in [Float(1), -1] {
                // The cyclic pair (k+1, k+2) has cross product +k; swap it for the -k face.
                let a = sign > 0 ? (k + 1) % 3 : (k + 2) % 3
                let b = sign > 0 ? (k + 2) % 3 : (k + 1) % 3
                let offset: Float = sign * halfSize[k]
                let outward: SIMD3<Float> = unit[k] * sign
                result.append(CardFace(
                    centre: worldPoint(unit[k] * offset),
                    normal: worldVector(outward),
                    axisU: worldVector(unit[a]),
                    axisV: worldVector(unit[b]),
                    halfU: halfSize[a],
                    halfV: halfSize[b]))
            }
        }
        return result
    }

    /// The distance `t` along `origin + t * direction` to the nearest surface point with t > 0
    /// (see `BoxFrame.hit`). Pass a unit `direction` to get metres.
    public func nearestHit(origin: SIMD3<Float>, direction: SIMD3<Float>) -> Float? {
        BoxFrame(self).hit(origin: origin, direction: direction)
    }

    /// A point given in the box's own frame, measured from its centre, in world coordinates.
    func worldPoint(_ local: SIMD3<Float>) -> SIMD3<Float> {
        centre + worldVector(local)
    }

    /// A direction given in the box's own frame, in world coordinates.
    func worldVector(_ local: SIMD3<Float>) -> SIMD3<Float> {
        let axes = CardMath.yawAxes(yaw)
        return axes.x * local.x + SIMD3(0, local.y, 0) + axes.z * local.z
    }
}

/// One face of a `CardPiece`: a rectangle `halfU` either side of `centre` along `axisU` and
/// `halfV` either side along `axisV`. The axes are unit vectors with `axisU` × `axisV` = `normal`.
public struct CardFace: Hashable, Sendable {
    public let centre: SIMD3<Float>
    public let normal: SIMD3<Float>
    public let axisU: SIMD3<Float>
    public let axisV: SIMD3<Float>
    public let halfU: Float
    public let halfV: Float
}

extension CardPiece {
    /// A box covering `rect` in plan view, from height `bottom` to height `top`.
    static func block(_ rect: PlanRect, bottom: Float, top: Float, material: Material, yaw: Float = 0) -> CardPiece {
        CardPiece(centre: SIMD3((rect.x0 + rect.x1) / 2, (bottom + top) / 2, -((rect.y0 + rect.y1) / 2)),
                  halfSize: SIMD3((rect.x1 - rect.x0) / 2, (top - bottom) / 2, (rect.y1 - rect.y0) / 2),
                  yaw: yaw, material: material)
    }
}

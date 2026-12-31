#if canImport(Metal)

import BentWorld
import simd

/// One vertex as the GPU reads it. Mesh vertices are not copied byte for byte: `Material` is a
/// one-byte Swift enum, not a 32-bit index, and `Mat4` and `Palette` hold arrays. The position
/// and light share one SIMD4 (light in w), and the material index follows at offset 16.
struct GPUVertex {
    var positionAndLight: SIMD4<Float>
    var material: UInt32

    init(_ vertex: MeshVertex) {
        positionAndLight = SIMD4(vertex.position, vertex.light)
        material = vertex.material.rawValue
    }
}

/// Per-frame values shared by every item, matching `FrameUniforms` in the shader.
struct GPUFrameUniforms {
    var view: simd_float4x4
    var projection: simd_float4x4
    var eye: SIMD4<Float>
    var fogColour: SIMD4<Float>
    var fogRange: SIMD4<Float>

    init(_ scene: FrameScene) {
        view = simd_float4x4(scene.camera.view)
        projection = simd_float4x4(scene.camera.projection)
        eye = SIMD4(scene.camera.eye, 0)
        fogColour = SIMD4(scene.fog.colour, 0)
        fogRange = SIMD4(scene.fog.start, scene.fog.end, 0, 0)
    }
}

/// Per-item values, matching `ItemUniforms` in the shader.
struct GPUItemUniforms {
    var model: simd_float4x4
    var clipA: SIMD4<Float>
    var clipB: SIMD4<Float>

    /// An item with no wedge is never clipped: each clip distance is the constant 1, which is
    /// positive everywhere. That is a zero normal with offset 1.
    static let unclipped = SIMD4<Float>(0, 0, 0, 1)

    init(_ item: DrawItem) {
        model = simd_float4x4(item.model)
        if let clip = item.clip {
            clipA = SIMD4(clip.first, 0)
            clipB = SIMD4(clip.second, 0)
        } else {
            clipA = GPUItemUniforms.unclipped
            clipB = GPUItemUniforms.unclipped
        }
    }
}

extension simd_float4x4 {
    /// The same matrix, with columns in the same order. Mat4 is column-major, as Metal expects.
    init(_ matrix: Mat4) {
        self.init(columns: (matrix.columns[0], matrix.columns[1], matrix.columns[2], matrix.columns[3]))
    }
}

#endif

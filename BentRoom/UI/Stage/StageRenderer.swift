#if canImport(Metal) && canImport(CoreVideo)

import BentAR
import BentRender
import BentWorld
import CoreGraphics
import CoreVideo
import Metal
import QuartzCore
import simd

/// Composes one `StageContent` frame into a texture, back to front: the backdrop, the floor grid,
/// the virtual rooms, then the held item. The scene is drawn by a `MetalRenderer` for the current
/// layout, which is replaced when the layout changes.
@MainActor
public final class StageRenderer {
    /// Samples per pixel for the virtual rooms and the held item: 4x, so card edges are smooth. Our choice.
    public static let appSampleCount = 4
    /// The plain backdrop: mid grey (sRGB 128), in linear light, as the target encodes it on write.
    public static let plainBackdropLinear = SIMD3<Float>(repeating: 0.2140)
    /// The floor grid's light strips: near white, opaque.
    static let gridLightColour = SIMD4<Float>(0.97, 0.97, 0.95, 1)
    /// The floor grid's dark edges: near black, so they show on a light floor. Half transparent,
    /// so they darken a floor without hiding its texture.
    static let gridDarkColour = SIMD4<Float>(0.03, 0.03, 0.03, 0.55)
    /// The held item's tile side, 132 points: about a third of a phone's width.
    static let tileSide = 132.0
    /// The tile's corner radius, 20 points: the rounding of an app icon, softened.
    static let tileCornerRadius = 20.0
    /// The tile's distance from the left edge, 24 points, in line with the screen margin.
    static let tileLeft = 24.0
    /// The tile's distance from the bottom edge, 120 points: clear of the home indicator and the
    /// thumb's reach from the bottom corner.
    static let tileBottom = 120.0
    /// The share of the tile's side that the item's bounds fill: leaves a 10% margin each side.
    static let itemFill: Float = 0.8
    /// Vertical field of view of the item's camera, 40 degrees: narrow, so the item is seen nearly flat.
    static let itemFieldOfView = Float.pi * 2 / 9
    /// Near and far planes for the item, in metres: the item is a few centimetres across.
    static let itemNear: Float = 0.01
    static let itemFar: Float = 2

    /// Pixels per point of the target, so that the tile and its margins keep their size on screen.
    public var scale: Double = 1

    public let device: MTLDevice
    /// Samples per pixel of the rooms and the held item. The tests pass the same count to `MetalRenderer`.
    private let sampleCount: Int
    private let commandQueue: MTLCommandQueue
    private let cameraPipeline: MTLRenderPipelineState
    private let plainPipeline: MTLRenderPipelineState
    private let gridPipeline: MTLRenderPipelineState
    private let overlayPipeline: MTLRenderPipelineState
    private let linearSampler: MTLSamplerState
    private let nearestSampler: MTLSamplerState
    private let textureCache: CVMetalTextureCache
    /// Draws held items into the tile. It has no layout, because props do not depend on one.
    private let itemRenderer: MetalRenderer
    private var current: (layout: RoomLayout, renderer: MetalRenderer)?
    private var sceneTexture: MTLTexture?
    private var tileTexture: MTLTexture?
    private var itemFrames: [MeshKey: ItemFrame] = [:]
    /// What the held tile last showed. The tile is drawn again only when this changes.
    private var drawnTile: TileState?
    /// How many times the held tile has been drawn. Tests read it to check that an unchanged tile is not redrawn.
    private(set) var tileDraws = 0

    public init(device: MTLDevice, sampleCount: Int = StageRenderer.appSampleCount) throws {
        self.device = device
        self.sampleCount = sampleCount
        guard let queue = device.makeCommandQueue() else {
            throw MetalRendererError.resourceCreationFailed("command queue")
        }
        commandQueue = queue
        let library: MTLLibrary
        do {
            library = try device.makeLibrary(source: StageShaders.source, options: nil)
        } catch {
            throw MetalRendererError.shaderCompilationFailed(error.localizedDescription)
        }
        cameraPipeline = try StageRenderer.makePipeline(device: device, library: library,
                                                        fragment: "cameraBackdrop", blended: false)
        plainPipeline = try StageRenderer.makePipeline(device: device, library: library,
                                                       fragment: "plainBackdrop", blended: false)
        gridPipeline = try StageRenderer.makePipeline(device: device, library: library,
                                                      fragment: "gridFragment", blended: true,
                                                      vertex: "gridVertex")
        overlayPipeline = try StageRenderer.makePipeline(device: device, library: library,
                                                         fragment: "overlayFragment", blended: true)

        let linear = MTLSamplerDescriptor()
        linear.minFilter = .linear
        linear.magFilter = .linear
        linear.sAddressMode = .clampToEdge
        linear.tAddressMode = .clampToEdge
        let nearest = MTLSamplerDescriptor()
        nearest.minFilter = .nearest
        nearest.magFilter = .nearest
        nearest.sAddressMode = .clampToEdge
        nearest.tAddressMode = .clampToEdge
        guard let linearState = device.makeSamplerState(descriptor: linear),
              let nearestState = device.makeSamplerState(descriptor: nearest) else {
            throw MetalRendererError.resourceCreationFailed("samplers")
        }
        linearSampler = linearState
        nearestSampler = nearestState

        var cache: CVMetalTextureCache?
        guard CVMetalTextureCacheCreate(kCFAllocatorDefault, nil, device, nil, &cache) == kCVReturnSuccess,
              let textureCache = cache else {
            throw MetalRendererError.resourceCreationFailed("texture cache")
        }
        self.textureCache = textureCache
        itemRenderer = try MetalRenderer(device: device, meshes: HeldItemMeshes(), sampleCount: sampleCount)
    }

    /// Bakes the scene's meshes for `layout`, and the held items' meshes, off the main actor, then
    /// uploads them here. The layout's renderer is installed only after its meshes are on the GPU, so
    /// a frame never draws a half-built layout. Call it before the level starts.
    public func prepare(layout: RoomLayout, meshes: [MeshKey]) async throws {
        let scene = StandardMeshes(layout: layout)
        let items = HeldItemMeshes()
        async let bakedScene = StageRenderer.bake(meshes, from: scene)
        async let bakedItems = StageRenderer.bake(meshes, from: items)
        let sceneMeshes = await bakedScene
        let itemMeshes = await bakedItems
        let sceneRenderer: MetalRenderer
        if let current, current.layout == layout {
            sceneRenderer = current.renderer
        } else {
            sceneRenderer = try MetalRenderer(device: device, meshes: scene, sampleCount: sampleCount)
        }
        try sceneRenderer.upload(sceneMeshes)
        try itemRenderer.upload(itemMeshes)
        current = (layout, sceneRenderer)
        // New item meshes may differ from the ones the tile was drawn with, even under the same key.
        drawnTile = nil
    }

    /// Bakes `keys` from `source`, one child task per key. Nothing here touches the GPU or the main
    /// actor, so the bake runs beside the screen.
    private nonisolated static func bake(_ keys: [MeshKey], from source: any MeshSource) async -> [MeshKey: Mesh] {
        await withTaskGroup(of: (MeshKey, Mesh).self) { group in
            for key in keys {
                group.addTask { (key, source.mesh(for: key)) }
            }
            var baked: [MeshKey: Mesh] = [:]
            for await (key, mesh) in group {
                baked[key] = mesh
            }
            return baked
        }
    }

    /// Presents `content` on `drawable`, which must be `bgra8Unorm_srgb`.
    public func draw(_ content: StageContent, to drawable: CAMetalDrawable) throws {
        guard let commandBuffer = commandQueue.makeCommandBuffer() else {
            throw MetalRendererError.resourceCreationFailed("command buffer")
        }
        try encode(content, into: drawable.texture, commandBuffer: commandBuffer)
        commandBuffer.present(drawable)
        commandBuffer.commit()
    }

    /// Records one frame into `target`, which must be `bgra8Unorm_srgb`. Every texture is created
    /// before the first encoder opens, so a failure leaves nothing half-encoded.
    public func encode(_ content: StageContent, into target: MTLTexture, commandBuffer: MTLCommandBuffer) throws {
        precondition(target.pixelFormat == MetalRenderer.drawableFormat,
                     "the stage draws into \(MetalRenderer.drawableFormat), not \(target.pixelFormat)")
        let opacity = Float(min(max(content.sceneOpacity, 0), 1))
        let sceneRenderer = try content.scene.map { try renderer(for: $0.layout) }
        let showsScene = content.scene != nil && opacity > 0
        // At full opacity the scene covers the backdrop, so the backdrop and the grid are skipped.
        let showsBackdrop = !(showsScene && opacity >= 1)
        let camera = try cameraTextures(for: content.backdrop)
        var sceneLayer: MTLTexture?
        if showsScene && opacity < 1 {
            sceneLayer = try offscreen(&sceneTexture, width: target.width, height: target.height)
        }
        var tile: MTLTexture?
        if content.heldItem != nil {
            tile = try offscreen(&tileTexture, width: tileSideInPixels, height: tileSideInPixels)
        }

        // The textures the backdrop reads must live until the GPU has finished the frame.
        if let camera {
            StageRenderer.keepAlive(camera, until: commandBuffer)
        }
        if let scene = content.scene, let sceneRenderer, showsScene {
            if let sceneLayer {
                try sceneRenderer.encode(scene, into: sceneLayer, commandBuffer: commandBuffer)
            } else {
                try sceneRenderer.encode(scene, into: target, commandBuffer: commandBuffer)
            }
        }
        if showsBackdrop {
            try drawBackdrop(content, camera: camera, into: target, commandBuffer: commandBuffer)
            if let grid = content.floorGrid {
                let strips = FloorGridStrips(area: grid.area)
                try drawFloorLines(dark: strips.dark, light: strips.light, camera: grid.camera, into: target,
                                   commandBuffer: commandBuffer)
            }
            if let path = content.walkedPath {
                let strips = FloorPathStrips(points: path.points)
                try drawFloorLines(dark: strips.dark, light: strips.light, camera: path.camera, into: target,
                                   commandBuffer: commandBuffer)
            }
        }
        if let sceneLayer {
            let full = Rect(x: 0, y: 0, width: Float(target.width), height: Float(target.height))
            try drawOverlay(sceneLayer, rect: full, radius: 0, opacity: opacity, into: target,
                            commandBuffer: commandBuffer)
        }
        if let key = content.heldItem, let tile {
            let state = TileState(key: key, side: tileSideInPixels, scale: scale)
            if state != drawnTile {
                try renderItem(key, into: tile, commandBuffer: commandBuffer)
                drawnTile = state
                tileDraws += 1
            }
            let rect = tileRect(in: target)
            try drawOverlay(tile, rect: rect, radius: Float(StageRenderer.tileCornerRadius * scale),
                            opacity: 1, into: target, commandBuffer: commandBuffer)
        }
    }

    // MARK: - Layout

    /// The scene renderer for `layout`. It is replaced when the layout differs from the last one.
    private func renderer(for layout: RoomLayout) throws -> MetalRenderer {
        if let current, current.layout == layout {
            return current.renderer
        }
        let renderer = try MetalRenderer(device: device, meshes: StandardMeshes(layout: layout),
                                         sampleCount: sampleCount)
        current = (layout, renderer)
        return renderer
    }

    // MARK: - Backdrop

    private func drawBackdrop(_ content: StageContent, camera: CameraTextures?, into target: MTLTexture,
                              commandBuffer: MTLCommandBuffer) throws {
        let encoder = try makeEncoder(target, load: .dontCare, commandBuffer: commandBuffer)
        switch content.backdrop {
        case .plain:
            encoder.setRenderPipelineState(plainPipeline)
            var colour = StageRenderer.plainBackdropLinear
            encoder.setFragmentBytes(&colour, length: MemoryLayout<SIMD3<Float>>.stride, index: 0)
        case .camera(_, let displayTransform):
            guard let camera else { preconditionFailure("camera textures are made for a camera backdrop") }
            encoder.setRenderPipelineState(cameraPipeline)
            // The view coordinates are normalised, with the origin at the top left, as the display
            // transform expects. The mirror flip happens before the inverse display transform.
            let inverse = displayTransform.inverted()
            var uniforms = BackdropUniforms(
                size: SIMD4(Float(target.width), Float(target.height), content.backdropMirrored ? 1 : 0, 0),
                linear: SIMD4(Float(inverse.a), Float(inverse.c), Float(inverse.b), Float(inverse.d)),
                offset: SIMD4(Float(inverse.tx), Float(inverse.ty), 0, 0))
            encoder.setFragmentBytes(&uniforms, length: MemoryLayout<BackdropUniforms>.stride, index: 0)
            encoder.setFragmentTexture(camera.luma, index: 0)
            encoder.setFragmentTexture(camera.chroma, index: 1)
            encoder.setFragmentSamplerState(linearSampler, index: 0)
        }
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
    }

    // MARK: - Floor lines

    /// Dark edges first, then light lines, so a dark edge never covers a light line. Each layer's
    /// vertices go in a buffer, because a long path is more than `setVertexBytes` takes.
    private func drawFloorLines(dark: [SIMD3<Float>], light: [SIMD3<Float>], camera: Camera,
                                into target: MTLTexture, commandBuffer: MTLCommandBuffer) throws {
        // Buffers are made before the encoder opens: a throw with an encoder open would leave it unended.
        let layers = try [(dark, StageRenderer.gridDarkColour), (light, StageRenderer.gridLightColour)]
            .filter { !$0.0.isEmpty }
            .map { triangles, colour -> (buffer: MTLBuffer, count: Int, colour: SIMD4<Float>) in
                let points = triangles.map { SIMD4($0, 1) }
                guard let buffer = device.makeBuffer(bytes: points, length: points.count * MemoryLayout<SIMD4<Float>>.stride,
                                                     options: .storageModeShared) else {
                    throw MetalRendererError.resourceCreationFailed("floor line vertices")
                }
                return (buffer, points.count, colour)
            }
        let viewProjection = camera.projection * camera.view
        let columns = viewProjection.columns
        var matrix = simd_float4x4(columns: (columns[0], columns[1], columns[2], columns[3]))
        let encoder = try makeEncoder(target, load: .load, commandBuffer: commandBuffer)
        encoder.setRenderPipelineState(gridPipeline)
        encoder.setVertexBytes(&matrix, length: MemoryLayout<simd_float4x4>.stride, index: 1)
        for layer in layers {
            encoder.setVertexBuffer(layer.buffer, offset: 0, index: 0)
            var fragment = layer.colour
            encoder.setFragmentBytes(&fragment, length: MemoryLayout<SIMD4<Float>>.stride, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: layer.count)
        }
        encoder.endEncoding()
    }

    // MARK: - Held item

    /// The item's tile. The item is drawn as seen from above, where a key shows its teeth, with
    /// north at the top of the tile. Nothing here depends on the scene, so mirroring never reaches it.
    private func renderItem(_ key: MeshKey, into tile: MTLTexture, commandBuffer: MTLCommandBuffer) throws {
        let frame = itemFrame(for: key)
        let tanHalf = tan(StageRenderer.itemFieldOfView / 2)
        let distance = frame.radius / (StageRenderer.itemFill * tanHalf)
        let eye = frame.centre + SIMD3(0, distance, 0)
        // Camera axes in scene coordinates: right is east (+x), up is north (-z), and the camera
        // looks down (-y). The columns are those axes, so the view is their inverse, the transpose.
        let rotation = Mat4(columns: SIMD4(1, 0, 0, 0), SIMD4(0, 0, 1, 0), SIMD4(0, -1, 0, 0), SIMD4(0, 0, 0, 1))
        let view = rotation * Mat4.translation(-eye)
        let projection = Mat4.perspective(verticalFieldOfView: StageRenderer.itemFieldOfView, aspect: 1,
                                          near: StageRenderer.itemNear, far: StageRenderer.itemFar)
        let paper = SceneBuilder.fogColour
        let scene = FrameScene(
            items: [DrawItem(mesh: key, model: .identity, clip: nil, mirrored: false,
                             palette: Looks.palette(wall: .slate), room: RoomID(0),
                             placement: Placement(transform: .identity, offset: Vec2(0, 0)))],
            camera: Camera(eye: eye, view: view, projection: projection),
            fog: Fog(colour: paper, start: 100, end: 200),
            eyeRoom: RoomID(0),
            eyePlacement: Placement(transform: .identity, offset: Vec2(0, 0)),
            layout: RoomLayout(roomSize: 1))
        try itemRenderer.encode(scene, into: tile, commandBuffer: commandBuffer)
    }

    /// The item's centre, and the half-width of its bounds across the floor, from its mesh vertices.
    private func itemFrame(for key: MeshKey) -> ItemFrame {
        if let frame = itemFrames[key] { return frame }
        let points = HeldItemMeshes().mesh(for: key).vertices.map(\.position)
        guard let first = points.first else {
            preconditionFailure("held item \(key.name) has no vertices")
        }
        var low = first
        var high = first
        for point in points {
            low = pointwiseMin(low, point)
            high = pointwiseMax(high, point)
        }
        let frame = ItemFrame(centre: (low + high) / 2, radius: max(high.x - low.x, high.z - low.z) / 2)
        itemFrames[key] = frame
        return frame
    }

    private var tileSideInPixels: Int {
        Int((StageRenderer.tileSide * scale).rounded())
    }

    /// Where the tile sits in `target`, in pixels from the top left.
    private func tileRect(in target: MTLTexture) -> Rect {
        let side = Float(tileSideInPixels)
        return Rect(x: Float(StageRenderer.tileLeft * scale),
                    y: Float(target.height) - Float(StageRenderer.tileBottom * scale) - side,
                    width: side, height: side)
    }

    // MARK: - Overlays

    /// Blends `texture` into `rect` of `target`, inside a rounded corner `radius`, at `opacity`.
    private func drawOverlay(_ texture: MTLTexture, rect: Rect, radius: Float, opacity: Float,
                             into target: MTLTexture, commandBuffer: MTLCommandBuffer) throws {
        var uniforms = OverlayUniforms(rect: SIMD4(rect.x, rect.y, rect.width, rect.height),
                                       shape: SIMD4(radius, opacity, 0, 0))
        let encoder = try makeEncoder(target, load: .load, commandBuffer: commandBuffer)
        encoder.setRenderPipelineState(overlayPipeline)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<OverlayUniforms>.stride, index: 0)
        encoder.setFragmentTexture(texture, index: 0)
        encoder.setFragmentSamplerState(nearestSampler, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
    }

    // MARK: - Textures

    /// The planes of one camera frame, made by the texture cache. They are kept until the command
    /// buffer completes, because the GPU reads them after `encode` returns.
    private final class CameraTextures: @unchecked Sendable {
        let luma: MTLTexture
        let chroma: MTLTexture
        let planes: [CVMetalTexture]

        init(luma: MTLTexture, chroma: MTLTexture, planes: [CVMetalTexture]) {
            self.luma = luma
            self.chroma = chroma
            self.planes = planes
        }
    }

    private func cameraTextures(for backdrop: StageContent.Backdrop) throws -> CameraTextures? {
        guard case .camera(let buffer, _) = backdrop else { return nil }
        let (lumaPlane, luma) = try planeTexture(buffer, plane: 0, format: .r8Unorm)
        let (chromaPlane, chroma) = try planeTexture(buffer, plane: 1, format: .rg8Unorm)
        return CameraTextures(luma: luma, chroma: chroma, planes: [lumaPlane, chromaPlane])
    }

    private func planeTexture(_ buffer: CVPixelBuffer, plane: Int,
                              format: MTLPixelFormat) throws -> (CVMetalTexture, MTLTexture) {
        var made: CVMetalTexture?
        let status = CVMetalTextureCacheCreateTextureFromImage(
            kCFAllocatorDefault, textureCache, buffer, nil, format,
            CVPixelBufferGetWidthOfPlane(buffer, plane), CVPixelBufferGetHeightOfPlane(buffer, plane),
            plane, &made)
        guard status == kCVReturnSuccess, let made, let texture = CVMetalTextureGetTexture(made) else {
            throw MetalRendererError.resourceCreationFailed("camera plane \(plane)")
        }
        return (made, texture)
    }

    /// A texture of the given size, reused while the size stays the same.
    private func offscreen(_ slot: inout MTLTexture?, width: Int, height: Int) throws -> MTLTexture {
        if let existing = slot, existing.width == width, existing.height == height {
            return existing
        }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: MetalRenderer.drawableFormat,
                                                                  width: width, height: height, mipmapped: false)
        descriptor.usage = [.renderTarget, .shaderRead]
        descriptor.storageMode = .private
        guard let texture = device.makeTexture(descriptor: descriptor) else {
            throw MetalRendererError.resourceCreationFailed("stage texture \(width)x\(height)")
        }
        slot = texture
        return texture
    }

    private func makeEncoder(_ target: MTLTexture, load: MTLLoadAction,
                             commandBuffer: MTLCommandBuffer) throws -> MTLRenderCommandEncoder {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].loadAction = load
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) else {
            throw MetalRendererError.resourceCreationFailed("stage encoder")
        }
        return encoder
    }

    /// Ties the camera's planes to the command buffer, so that they are released only after the GPU
    /// has read them. Nonisolated, so the completion handler is not bound to the main actor.
    nonisolated private static func keepAlive(_ textures: CameraTextures, until commandBuffer: MTLCommandBuffer) {
        commandBuffer.addCompletedHandler { _ in
            _ = textures
        }
    }

    // MARK: - Pipelines

    private static func makePipeline(device: MTLDevice, library: MTLLibrary, fragment: String, blended: Bool,
                                     vertex: String = "fullscreenVertex") throws -> MTLRenderPipelineState {
        guard let vertexFunction = library.makeFunction(name: vertex),
              let fragmentFunction = library.makeFunction(name: fragment) else {
            throw MetalRendererError.shaderCompilationFailed("\(vertex) or \(fragment) is missing")
        }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = vertexFunction
        descriptor.fragmentFunction = fragmentFunction
        let colour = descriptor.colorAttachments[0]
        colour?.pixelFormat = MetalRenderer.drawableFormat
        if blended {
            colour?.isBlendingEnabled = true
            colour?.sourceRGBBlendFactor = .sourceAlpha
            colour?.destinationRGBBlendFactor = .oneMinusSourceAlpha
            colour?.sourceAlphaBlendFactor = .one
            colour?.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        }
        do {
            return try device.makeRenderPipelineState(descriptor: descriptor)
        } catch {
            throw MetalRendererError.pipelineCreationFailed(error.localizedDescription)
        }
    }
}

/// Mesh source for held items. Items are props, so no room is baked for them.
private struct HeldItemMeshes: MeshSource {
    func mesh(for key: MeshKey) -> Mesh {
        PropMeshes.mesh(for: key) ?? Mesh()
    }
}

/// The inputs of the held tile's picture. Any change to them means the tile must be drawn again.
private struct TileState: Equatable {
    let key: MeshKey
    let side: Int
    let scale: Double
}

/// Where a held item sits: its centre, and half its width across the floor, in metres.
private struct ItemFrame {
    let centre: SIMD3<Float>
    let radius: Float
}

/// A rectangle in target pixels, from the top left.
private struct Rect {
    let x: Float
    let y: Float
    let width: Float
    let height: Float
}

/// Uniforms for the backdrop shader, matching `BackdropUniforms` in `StageShaders`.
private struct BackdropUniforms {
    var size: SIMD4<Float>
    var linear: SIMD4<Float>
    var offset: SIMD4<Float>
}

/// Uniforms for the overlay shader, matching `OverlayUniforms` in `StageShaders`.
private struct OverlayUniforms {
    var rect: SIMD4<Float>
    var shape: SIMD4<Float>
}

#endif

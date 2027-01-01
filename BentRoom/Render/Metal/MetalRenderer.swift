#if canImport(Metal)

import BentWorld
import Metal
import simd

/// Draws `FrameScene`s on the GPU. The app encodes frames into a texture the stage composes, and the
/// tests read frames back to compare them with `ReferenceCaster`. Both paths share one encoder.
public final class MetalRenderer {
    /// The format of offscreen frames: 8-bit sRGB, so the hardware encodes the linear colours
    /// the shader writes, and readback gives the same sRGB bytes as the reference caster.
    public static let offscreenFormat = MTLPixelFormat.rgba8Unorm_srgb
    /// The format of app drawables. It is sRGB too, but a different format needs its own pipeline.
    public static let drawableFormat = MTLPixelFormat.bgra8Unorm_srgb
    /// Depth is 32-bit float: exact enough for a 1 cm near plane at room scale.
    static let depthFormat = MTLPixelFormat.depth32Float
    /// Readback rows are padded to 256 bytes, the largest alignment any Mac GPU asks for. The
    /// same copy then works on Apple silicon and on Intel Macs.
    static let readbackRowAlignment = 256
    /// Buffer slots. Vertex buffers use slot 0, which the vertex descriptor fixes.
    static let vertexBufferSlot = 0
    static let vertexFrameSlot = 1
    static let vertexItemSlot = 2
    static let fragmentFrameSlot = 0
    static let fragmentPaletteSlot = 1

    /// Samples per pixel: 1 for the reference comparisons, 4 for the app. Chosen at init.
    public let sampleCount: Int
    public let device: MTLDevice
    private let commandQueue: MTLCommandQueue
    private let meshSource: any MeshSource
    private let offscreenPipeline: MTLRenderPipelineState
    private let drawablePipeline: MTLRenderPipelineState
    private let depthState: MTLDepthStencilState
    /// Built on first use. A nil entry records a mesh with nothing to draw, so it is not rebuilt.
    private var meshes: [MeshKey: GPUMesh?] = [:]
    /// Attachments kept between frames, reused while their size and format stay the same.
    private var depthCache: MTLTexture?
    private var multisampleCache: MTLTexture?

    /// Compiles the shaders and pipelines. Meshes are fetched from `meshes` the first time a
    /// frame draws them, then kept as GPU buffers. `sampleCount` is 1 or 4.
    public init(device: MTLDevice, meshes: any MeshSource, sampleCount: Int = 1) throws {
        precondition(sampleCount == 1 || sampleCount == 4, "sample count must be 1 or 4, not \(sampleCount)")
        guard device.supportsTextureSampleCount(sampleCount) else {
            throw MetalRendererError.resourceCreationFailed("\(sampleCount)x multisampling")
        }
        self.sampleCount = sampleCount
        self.device = device
        self.meshSource = meshes
        guard let queue = device.makeCommandQueue() else {
            throw MetalRendererError.resourceCreationFailed("command queue")
        }
        commandQueue = queue
        let library: MTLLibrary
        do {
            library = try device.makeLibrary(source: MetalShaders.source, options: nil)
        } catch {
            throw MetalRendererError.shaderCompilationFailed(error.localizedDescription)
        }
        offscreenPipeline = try MetalRenderer.makePipeline(device: device, library: library,
                                                           colourFormat: MetalRenderer.offscreenFormat,
                                                           sampleCount: sampleCount)
        drawablePipeline = try MetalRenderer.makePipeline(device: device, library: library,
                                                          colourFormat: MetalRenderer.drawableFormat,
                                                          sampleCount: sampleCount)
        let depth = MTLDepthStencilDescriptor()
        // Nearer surfaces win, and the surface that wins is recorded for the surfaces behind it.
        depth.depthCompareFunction = .less
        depth.isDepthWriteEnabled = true
        guard let state = device.makeDepthStencilState(descriptor: depth) else {
            throw MetalRendererError.resourceCreationFailed("depth state")
        }
        depthState = state
    }

    /// Records `scene` into `colour`, which must be `drawableFormat`. The depth buffer is kept
    /// between frames and rebuilt only when `colour`'s size changes. The caller commits.
    public func encode(_ scene: FrameScene, into colour: MTLTexture, commandBuffer: MTLCommandBuffer) throws {
        precondition(colour.pixelFormat == MetalRenderer.drawableFormat,
                     "encode(_:into:) needs a \(MetalRenderer.drawableFormat) texture, not \(colour.pixelFormat)")
        try encodeFrame(scene, into: colour, pipeline: drawablePipeline, commandBuffer: commandBuffer)
    }

    /// Uploads meshes that the caller has already baked, so that the first frame that draws them does
    /// not stall. Keys that are already on the GPU are kept as they are.
    public func upload(_ baked: [MeshKey: Mesh]) throws {
        for (key, mesh) in baked where meshes[key] == nil {
            meshes[key] = .some(try makeGPUMesh(mesh, key: key))
        }
    }

    /// Renders `scene` into an offscreen image of `width` by `height` pixels, and reads it back.
    /// Row 0 is the top row, as in `ReferenceCaster.render`. Alpha is always 255.
    public func renderOffscreen(_ scene: FrameScene, width: Int, height: Int) throws -> CasterImage {
        precondition(width > 0 && height > 0, "an image needs a positive size")
        let colour = try makeTexture(width: width, height: height, format: MetalRenderer.offscreenFormat,
                                     usage: .renderTarget)
        let commandBuffer = try makeCommandBuffer()
        try encodeFrame(scene, into: colour, pipeline: offscreenPipeline, commandBuffer: commandBuffer)

        // A private texture cannot be read by the CPU, so the GPU copies it into a shared buffer.
        let rowBytes = MetalRenderer.alignedRowBytes(width: width)
        guard let readback = device.makeBuffer(length: rowBytes * height, options: .storageModeShared) else {
            throw MetalRendererError.resourceCreationFailed("readback buffer")
        }
        guard let blit = commandBuffer.makeBlitCommandEncoder() else {
            throw MetalRendererError.resourceCreationFailed("blit encoder")
        }
        blit.copy(from: colour, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
                  sourceSize: MTLSize(width: width, height: height, depth: 1),
                  to: readback, destinationOffset: 0,
                  destinationBytesPerRow: rowBytes, destinationBytesPerImage: rowBytes * height)
        blit.endEncoding()
        try commitAndWait(commandBuffer)

        let rowPixels = width * 4
        var pixels = [UInt8](repeating: 0, count: rowPixels * height)
        let source = readback.contents().bindMemory(to: UInt8.self, capacity: rowBytes * height)
        for row in 0..<height {
            for byte in 0..<rowPixels {
                pixels[row * rowPixels + byte] = source[row * rowBytes + byte]
            }
        }
        return CasterImage(width: width, height: height, pixels: pixels)
    }

    // MARK: - Encoding

    /// Records one frame into `target`. The colour is cleared to the fog colour, so pixels that no item
    /// covers show fog, as they do in the reference caster. At 4x, the frame is drawn into a multisample
    /// colour and resolved into `target`, which the caller reads.
    private func encodeFrame(_ scene: FrameScene, into target: MTLTexture,
                             pipeline: MTLRenderPipelineState, commandBuffer: MTLCommandBuffer) throws {
        // Meshes are built before the encoder opens: a throw with an encoder open would leave it unended.
        let gpuMeshes = try scene.items.map { try gpuMesh(for: $0.mesh) }
        let depth = try attachment(&depthCache, like: target, format: MetalRenderer.depthFormat)
        let pass = MTLRenderPassDescriptor()
        if sampleCount > 1 {
            let colour = try attachment(&multisampleCache, like: target, format: target.pixelFormat)
            pass.colorAttachments[0].texture = colour
            pass.colorAttachments[0].resolveTexture = target
            pass.colorAttachments[0].storeAction = .multisampleResolve
        } else {
            pass.colorAttachments[0].texture = target
            pass.colorAttachments[0].storeAction = .store
        }
        pass.colorAttachments[0].loadAction = .clear
        let fog = scene.fog.colour
        pass.colorAttachments[0].clearColor = MTLClearColor(red: Double(fog.x), green: Double(fog.y),
                                                            blue: Double(fog.z), alpha: 1)
        pass.depthAttachment.texture = depth
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.clearDepth = 1
        pass.depthAttachment.storeAction = .dontCare

        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) else {
            throw MetalRendererError.resourceCreationFailed("render encoder")
        }
        encoder.setRenderPipelineState(pipeline)
        encoder.setDepthStencilState(depthState)
        // Meshes are wound anticlockwise seen from outside, so their back faces are the ones behind.
        encoder.setCullMode(.back)

        var frame = GPUFrameUniforms(scene)
        encoder.setVertexBytes(&frame, length: MemoryLayout<GPUFrameUniforms>.stride,
                               index: MetalRenderer.vertexFrameSlot)
        encoder.setFragmentBytes(&frame, length: MemoryLayout<GPUFrameUniforms>.stride,
                                 index: MetalRenderer.fragmentFrameSlot)

        for (item, built) in zip(scene.items, gpuMeshes) {
            guard let mesh = built else { continue }
            // A mirrored model has a negative determinant, which reverses every triangle's winding.
            encoder.setFrontFacing(item.mirrored ? .clockwise : .counterClockwise)
            var itemUniforms = GPUItemUniforms(item)
            encoder.setVertexBuffer(mesh.vertices, offset: 0, index: MetalRenderer.vertexBufferSlot)
            encoder.setVertexBytes(&itemUniforms, length: MemoryLayout<GPUItemUniforms>.stride,
                                   index: MetalRenderer.vertexItemSlot)
            let palette = item.palette.colours.map { SIMD4($0, 0) }
            encoder.setFragmentBytes(palette, length: palette.count * MemoryLayout<SIMD4<Float>>.stride,
                                     index: MetalRenderer.fragmentPaletteSlot)
            encoder.drawIndexedPrimitives(type: .triangle, indexCount: mesh.indexCount, indexType: .uint32,
                                          indexBuffer: mesh.indices, indexBufferOffset: 0)
        }
        encoder.endEncoding()
    }

    // MARK: - Resources

    /// GPU buffers for one mesh.
    private struct GPUMesh {
        let vertices: MTLBuffer
        let indices: MTLBuffer
        let indexCount: Int
    }

    private func gpuMesh(for key: MeshKey) throws -> GPUMesh? {
        if let cached = meshes[key] { return cached }
        let built = try makeGPUMesh(meshSource.mesh(for: key), key: key)
        meshes[key] = .some(built)
        return built
    }

    /// The GPU buffers for `mesh`, or nil when it has nothing to draw.
    private func makeGPUMesh(_ mesh: Mesh, key: MeshKey) throws -> GPUMesh? {
        guard !mesh.vertices.isEmpty && !mesh.indices.isEmpty else { return nil }
        let vertices = mesh.vertices.map(GPUVertex.init)
        guard let vertexBuffer = device.makeBuffer(bytes: vertices,
                                                   length: vertices.count * MemoryLayout<GPUVertex>.stride,
                                                   options: .storageModeShared),
              let indexBuffer = device.makeBuffer(bytes: mesh.indices,
                                                  length: mesh.indices.count * MemoryLayout<UInt32>.stride,
                                                  options: .storageModeShared) else {
            throw MetalRendererError.resourceCreationFailed("buffers for mesh \(key.name)")
        }
        return GPUMesh(vertices: vertexBuffer, indices: indexBuffer, indexCount: mesh.indices.count)
    }

    private func makeCommandBuffer() throws -> MTLCommandBuffer {
        guard let commandBuffer = commandQueue.makeCommandBuffer() else {
            throw MetalRendererError.resourceCreationFailed("command buffer")
        }
        return commandBuffer
    }

    private func makeTexture(width: Int, height: Int, format: MTLPixelFormat,
                             usage: MTLTextureUsage) throws -> MTLTexture {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: width,
                                                                  height: height, mipmapped: false)
        descriptor.usage = usage
        descriptor.storageMode = .private
        guard let texture = device.makeTexture(descriptor: descriptor) else {
            throw MetalRendererError.resourceCreationFailed("\(format) texture \(width)x\(height)")
        }
        return texture
    }

    /// A render attachment the size of `target`, with this renderer's sample count, kept in `slot` while
    /// its size and format stay the same. Attachments are never read after their pass, so they are
    /// memoryless where the GPU allows it.
    private func attachment(_ slot: inout MTLTexture?, like target: MTLTexture,
                            format: MTLPixelFormat) throws -> MTLTexture {
        if let existing = slot, existing.width == target.width, existing.height == target.height,
           existing.pixelFormat == format {
            return existing
        }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: target.width,
                                                                  height: target.height, mipmapped: false)
        if sampleCount > 1 {
            descriptor.textureType = .type2DMultisample
            descriptor.sampleCount = sampleCount
        }
        descriptor.usage = .renderTarget
        descriptor.storageMode = MetalRenderer.attachmentStorageMode(for: device)
        guard let texture = device.makeTexture(descriptor: descriptor) else {
            throw MetalRendererError.resourceCreationFailed("\(format) attachment \(target.width)x\(target.height)")
        }
        slot = texture
        return texture
    }

    /// Where attachments live. Memoryless keeps them in the on-chip tile memory of Apple GPUs, where
    /// they cost no memory bandwidth. The simulator and non-Apple GPUs may not support memoryless, so
    /// they use private memory, which also works.
    static func attachmentStorageMode(for device: MTLDevice) -> MTLStorageMode {
        #if targetEnvironment(simulator)
        return .private
        #else
        return device.supportsFamily(.apple1) ? .memoryless : .private
        #endif
    }

    /// Commits and waits, then reports a failed command buffer as an error.
    private func commitAndWait(_ commandBuffer: MTLCommandBuffer) throws {
        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()
        guard commandBuffer.status == .completed else {
            let reason = commandBuffer.error?.localizedDescription ?? "status \(commandBuffer.status.rawValue)"
            throw MetalRendererError.commandBufferFailed(reason)
        }
    }

    private static func alignedRowBytes(width: Int) -> Int {
        let bytes = width * 4
        return (bytes + readbackRowAlignment - 1) / readbackRowAlignment * readbackRowAlignment
    }

    private static func makePipeline(device: MTLDevice, library: MTLLibrary, colourFormat: MTLPixelFormat,
                                     sampleCount: Int) throws -> MTLRenderPipelineState {
        guard let vertexFunction = library.makeFunction(name: "vertexMain"),
              let fragmentFunction = library.makeFunction(name: "fragmentMain") else {
            throw MetalRendererError.shaderCompilationFailed("vertexMain or fragmentMain is missing")
        }
        // The attributes read a GPUVertex: position and light as float4, then material as uint.
        let vertexDescriptor = MTLVertexDescriptor()
        vertexDescriptor.attributes[0].format = .float4
        vertexDescriptor.attributes[0].offset = 0
        vertexDescriptor.attributes[0].bufferIndex = vertexBufferSlot
        guard let materialOffset = MemoryLayout<GPUVertex>.offset(of: \GPUVertex.material) else {
            throw MetalRendererError.pipelineCreationFailed("GPUVertex has no material field")
        }
        vertexDescriptor.attributes[1].format = .uint
        vertexDescriptor.attributes[1].offset = materialOffset
        vertexDescriptor.attributes[1].bufferIndex = vertexBufferSlot
        vertexDescriptor.layouts[vertexBufferSlot].stride = MemoryLayout<GPUVertex>.stride

        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = vertexFunction
        descriptor.fragmentFunction = fragmentFunction
        descriptor.vertexDescriptor = vertexDescriptor
        descriptor.colorAttachments[0].pixelFormat = colourFormat
        descriptor.depthAttachmentPixelFormat = depthFormat
        descriptor.rasterSampleCount = sampleCount
        do {
            return try device.makeRenderPipelineState(descriptor: descriptor)
        } catch {
            throw MetalRendererError.pipelineCreationFailed(error.localizedDescription)
        }
    }
}

#endif

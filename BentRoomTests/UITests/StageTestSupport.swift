#if canImport(Metal) && canImport(CoreVideo)

import BentRender
import BentUI
import BentWorld
import CoreVideo
import Metal
import XCTest

/// One rendered stage frame, read back from the GPU: `bgra8Unorm_srgb` bytes, row 0 at the top.
struct StagePicture {
    let width: Int
    let height: Int
    let bytes: [UInt8]

    /// The sRGB channels of a pixel, 0 to 255.
    func srgb(_ x: Int, _ y: Int) -> (r: Int, g: Int, b: Int) {
        let i = (y * width + x) * 4
        return (Int(bytes[i + 2]), Int(bytes[i + 1]), Int(bytes[i]))
    }

    /// The largest channel difference between this picture and `other`, over every pixel.
    func maxDifference(_ other: StagePicture) -> Int {
        precondition(width == other.width && height == other.height, "pictures differ in size")
        var worst = 0
        for i in stride(from: 0, to: bytes.count, by: 4) {
            for c in 0..<3 {
                worst = max(worst, abs(Int(bytes[i + c]) - Int(other.bytes[i + c])))
            }
        }
        return worst
    }
}

/// Renders `StageContent` through a `StageRenderer` into a texture and reads it back.
@MainActor
struct StageHarness {
    let device: MTLDevice
    let queue: MTLCommandQueue

    init() throws {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else {
            // CI must not pass by skipping: a runner without Metal is a broken runner.
            if ProcessInfo.processInfo.environment["CI"] != nil {
                throw NSError(domain: "StageHarness", code: 1, userInfo: [NSLocalizedDescriptionKey:
                    "no Metal device on a CI run, so the stage tests cannot run"])
            }
            throw XCTSkip("no Metal device on this machine")
        }
        self.device = device
        self.queue = queue
    }

    func render(_ stage: StageRenderer, _ content: StageContent, width: Int = StageTestScenes.frameSize,
                height: Int = StageTestScenes.frameSize) throws -> StagePicture {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: MetalRenderer.drawableFormat,
                                                                  width: width, height: height, mipmapped: false)
        // Shared storage, so the CPU can read the texture after the command buffer completes.
        descriptor.storageMode = .shared
        descriptor.usage = [.renderTarget]
        guard let target = device.makeTexture(descriptor: descriptor),
              let commandBuffer = queue.makeCommandBuffer() else {
            throw MetalRendererError.resourceCreationFailed("test target")
        }
        try stage.encode(content, into: target, commandBuffer: commandBuffer)
        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()
        XCTAssertEqual(commandBuffer.status, .completed, commandBuffer.error?.localizedDescription ?? "")
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        target.getBytes(&bytes, bytesPerRow: width * 4,
                        from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        return StagePicture(width: width, height: height, bytes: bytes)
    }
}

/// Synthetic camera frames and virtual scenes shared by the stage tests.
enum StageTestScenes {
    /// Side of the square test frames, in pixels: large enough to see a 3 cm line, quick to read back.
    static let frameSize = 256
    /// Side of the synthetic camera image, in pixels. Even, so chroma samples fall on whole 2 by 2 blocks.
    static let imageSize = 64
    /// Eye height, in metres: a standing adult's eye level.
    static let eyeHeight: Float = 1.5
    /// Vertical field of view, 60 degrees, as the phone's portrait view is close to this.
    static let fieldOfView = Float.pi / 3
    static let near: Float = 0.01
    static let far: Float = 30
    /// Camera pitch, in radians: negative tilts the camera down, so the floor shows.
    static let pitch: Float = -0.15
    /// Largest channel difference, on the 0 to 255 scale, between two renders that should match.
    static let matchTolerance = 2

    static let layout = RoomLayout(roomSize: 1.2)

    /// Camera-to-scene transform for an eye at `eye` (metres, plan coordinates) looking along `heading` (degrees).
    static func cameraToScene(eye: Vec2, headingDegrees: Double, height: Float = eyeHeight) -> Mat4 {
        let radians = headingDegrees * Double.pi / 180
        let yaw = Float(atan2(sin(radians), cos(radians))) - Float.pi / 2
        return Mat4.translation(SIMD3(Float(eye.x), height, -Float(eye.y)))
            * Mat4.rotationY(yaw) * Mat4.rotationX(pitch)
    }

    /// A camera's view matrix: the inverse of `cameraToScene`, which is the same rotations taken
    /// backwards and the translation negated.
    static func view(eye: Vec2, headingDegrees: Double, height: Float = eyeHeight,
                     pitch: Float = pitch) -> Mat4 {
        let radians = headingDegrees * Double.pi / 180
        let yaw = Float(atan2(sin(radians), cos(radians))) - Float.pi / 2
        let position = SIMD3(Float(eye.x), height, -Float(eye.y))
        return Mat4.rotationX(-pitch) * Mat4.rotationY(-yaw) * Mat4.translation(-position)
    }

    static func projection() -> Mat4 {
        Mat4.perspective(verticalFieldOfView: fieldOfView, aspect: 1, near: near, far: far)
    }

    /// A one-room scene seen from `eye`, in the loop look.
    static func scene(eye: Vec2 = Vec2(0.15, -0.1), headingDegrees: Double = 20, layout: RoomLayout = layout,
                      pose: D4 = .identity) -> FrameScene {
        let graph = TorusGraph()
        return SceneBuilder.scene(SceneInput(
            graph: graph, state: PlayerState(room: graph.start, pose: pose, cell: GridCell(x: 0, y: 0)),
            grid: PlayGrid(columns: 2, rows: 2), layout: layout, looks: [Looks.loop],
            cameraToScene: cameraToScene(eye: eye, headingDegrees: headingDegrees),
            projection: projection()))
    }
}

/// Makes a bi-planar full-range 4:2:0 camera frame, IOSurface-backed as ARKit's frames are.
/// `colour` gives each pixel's sRGB colour in 0 to 1; chroma comes from each 2 by 2 block's top left.
func makeCameraFrame(width: Int = StageTestScenes.imageSize, height: Int = StageTestScenes.imageSize,
                     colour: (Int, Int) -> (Double, Double, Double)) throws -> CVPixelBuffer {
    let attributes: [String: Any] = [
        kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](),
        kCVPixelBufferMetalCompatibilityKey as String: true,
    ]
    var made: CVPixelBuffer?
    guard CVPixelBufferCreate(kCFAllocatorDefault, width, height,
                              kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
                              attributes as CFDictionary, &made) == kCVReturnSuccess, let buffer = made else {
        throw MetalRendererError.resourceCreationFailed("camera test frame")
    }
    CVPixelBufferLockBaseAddress(buffer, [])
    defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
    let lumaBase = CVPixelBufferGetBaseAddressOfPlane(buffer, 0)!.assumingMemoryBound(to: UInt8.self)
    let lumaStride = CVPixelBufferGetBytesPerRowOfPlane(buffer, 0)
    let chromaBase = CVPixelBufferGetBaseAddressOfPlane(buffer, 1)!.assumingMemoryBound(to: UInt8.self)
    let chromaStride = CVPixelBufferGetBytesPerRowOfPlane(buffer, 1)
    func byte(_ value: Double) -> UInt8 {
        UInt8(max(0, min(255, (value * 255).rounded())))
    }
    // BT.601, full range: the same matrix as Apple's ARKit Metal template.
    for y in 0..<height {
        for x in 0..<width {
            let (r, g, b) = colour(x, y)
            lumaBase[y * lumaStride + x] = byte(0.299 * r + 0.587 * g + 0.114 * b)
        }
    }
    for cy in 0..<(height / 2) {
        for cx in 0..<(width / 2) {
            let (r, g, b) = colour(cx * 2, cy * 2)
            chromaBase[cy * chromaStride + cx * 2] = byte(-0.168736 * r - 0.331264 * g + 0.5 * b + 0.5)
            chromaBase[cy * chromaStride + cx * 2 + 1] = byte(0.5 * r - 0.418688 * g - 0.081312 * b + 0.5)
        }
    }
    return buffer
}

/// The sRGB transfer function, decoding a 0 to 1 value to linear light.
func srgbToLinear(_ value: Double) -> Double {
    value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
}

/// The inverse of `srgbToLinear`.
func linearToSRGB(_ value: Double) -> Double {
    value <= 0.0031308 ? value * 12.92 : 1.055 * pow(value, 1 / 2.4) - 0.055
}

#endif

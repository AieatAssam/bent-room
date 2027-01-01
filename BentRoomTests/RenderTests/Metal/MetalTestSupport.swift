#if canImport(Metal)

import BentWorld
@testable import BentRender
import Foundation
import ImageIO
import Metal
import XCTest

/// Meshes baked once for the whole test run and shared by every test. Baking a room is slow in
/// a debug build, and every scene here uses the same layout.
final class SharedMeshes: MeshSource, @unchecked Sendable {
    static let shared = SharedMeshes(baker: StandardMeshes(layout: MetalScenes.layout))

    private let lock = NSLock()
    private let baker: StandardMeshes
    private var meshes: [MeshKey: Mesh] = [:]

    private init(baker: StandardMeshes) {
        self.baker = baker
    }

    func mesh(for key: MeshKey) -> Mesh {
        lock.lock()
        defer { lock.unlock() }
        if let mesh = meshes[key] { return mesh }
        let mesh = baker.mesh(for: key)
        meshes[key] = mesh
        return mesh
    }
}

/// The scenes the Metal tests compare. Each value is explained where it is set.
enum MetalScenes {
    /// Side of one room, in metres: the middle of the 0.9 to 1.5 m range the brief allows.
    static let roomSize = 1.2
    static let layout = RoomLayout(roomSize: roomSize)
    /// Frame side for the main comparisons, in pixels: small enough for the slow caster in debug.
    static let frameSize = 256
    /// Eye height, in metres: a standing adult's eye level.
    static let eyeHeight: Float = 1.5
    /// Vertical field of view, 60 degrees: a phone's view in portrait is close to this.
    static let verticalFieldOfView = Float.pi / 3
    /// Near plane, in metres: the brief's 1 cm, which the doorway crossings test against.
    static let near: Float = 0.01
    static let far: Float = 30
    /// Camera pitch, in radians: a slight downward tilt, so floors show in the frames.
    static let pitch: Float = -0.15

    static let grid2x2 = PlayGrid(columns: 2, rows: 2)
    static let grid3x3 = PlayGrid(columns: 3, rows: 3)

    /// A unit plan direction for an angle in degrees, anticlockwise from east.
    static func heading(degrees: Double) -> Vec2 {
        let radians = degrees * Double.pi / 180
        return Vec2(cos(radians), sin(radians))
    }

    /// The camera for an eye at a plan point (in metres, from the player's cell centre) looking along
    /// `heading`. Yaw 0 looks east; a camera looks down −z, so the yaw is taken off that by a quarter turn.
    static func cameraToScene(eye: Vec2, heading: Vec2) -> Mat4 {
        let yaw = Float(atan2(heading.y, heading.x)) - Float.pi / 2
        return .translation(SIMD3(Float(eye.x), eyeHeight, -Float(eye.y)))
            * .rotationY(yaw) * .rotationX(pitch)
    }

    static func input(graph: any RoomGraph, state: PlayerState, grid: PlayGrid, looks: [RoomLook],
                      eye: Vec2, heading: Vec2, depthLimit: Int = Visibility.defaultDepthLimit) -> SceneInput {
        SceneInput(graph: graph, state: state, grid: grid, layout: layout, looks: looks,
                   cameraToScene: cameraToScene(eye: eye, heading: heading),
                   projection: .perspective(verticalFieldOfView: verticalFieldOfView, aspect: 1,
                                            near: near, far: far),
                   depthLimit: depthLimit)
    }

    /// The bent level's room looks, one per room, as the game uses them.
    static let bentLooks = Looks.bent(roomCount: HyperbolicGraph().roomCount)
}

/// How close the two renderers must agree, measured on the frames the tests compare.
enum MetalTolerance {
    /// Mean absolute difference per colour channel, on the 0 to 255 scale. The worst scene measured
    /// 0.02, so this allows a few times that for rounding in the sRGB encode and at edges.
    static let meanAbsolute = 0.1
    /// Fraction of pixels where some channel differs by more than `channel`. The worst scene
    /// measured 0.0002, about 13 pixels of 65536; this allows edge pixels and nothing more.
    static let fractionOver = 0.001
    /// The channel difference, on the 0 to 255 scale, above which a pixel counts as different.
    static let channel = 8
    /// How many times the tolerances a deliberately broken frame must exceed, so that a negative
    /// control fails by a clear margin rather than just over the line.
    static let negativeMargin = 3.0
}

/// Two frames of the same scene, one from each renderer, and how far apart they are.
struct FrameComparison {
    let name: String
    let metal: CasterImage
    let reference: CasterImage

    var meanAbsolute: Double { FrameMetrics.meanAbsolute(metal, reference) }
    var fractionOver: Double { FrameMetrics.fractionOver(metal, reference, channel: MetalTolerance.channel) }

    var report: String {
        "\(name): mean absolute difference \(String(format: "%.3f", meanAbsolute)) of 255, "
            + "\(String(format: "%.5f", fractionOver)) of pixels over \(MetalTolerance.channel)"
    }
}

enum FrameMetrics {
    static func meanAbsolute(_ a: CasterImage, _ b: CasterImage) -> Double {
        precondition(a.width == b.width && a.height == b.height, "frames differ in size")
        var total = 0
        for pixel in stride(from: 0, to: a.pixels.count, by: 4) {
            for channel in 0..<3 {
                total += abs(Int(a.pixels[pixel + channel]) - Int(b.pixels[pixel + channel]))
            }
        }
        return Double(total) / Double(a.width * a.height * 3)
    }

    static func fractionOver(_ a: CasterImage, _ b: CasterImage, channel: Int) -> Double {
        Double(differingPixels(a, b, channel: channel)) / Double(a.width * a.height)
    }

    /// The number of pixels where some colour channel differs by more than `channel`.
    static func differingPixels(_ a: CasterImage, _ b: CasterImage, channel: Int) -> Int {
        precondition(a.width == b.width && a.height == b.height, "frames differ in size")
        var count = 0
        for pixel in stride(from: 0, to: a.pixels.count, by: 4) {
            let worst = (0..<3).map { abs(Int(a.pixels[pixel + $0]) - Int(b.pixels[pixel + $0])) }.max() ?? 0
            if worst > channel { count += 1 }
        }
        return count
    }

    /// The reference frame, faded, with every pixel that differs from the Metal frame in red.
    static func differenceImage(_ metal: CasterImage, _ reference: CasterImage, channel: Int) -> CasterImage {
        var pixels = reference.pixels
        for pixel in stride(from: 0, to: pixels.count, by: 4) {
            let worst = (0..<3).map { abs(Int(metal.pixels[pixel + $0]) - Int(reference.pixels[pixel + $0])) }.max() ?? 0
            if worst > channel {
                pixels[pixel] = 255
                pixels[pixel + 1] = 0
                pixels[pixel + 2] = 0
            } else {
                for c in 0..<3 { pixels[pixel + c] = UInt8(Int(reference.pixels[pixel + c]) / 2 + 127) }
            }
        }
        return CasterImage(width: reference.width, height: reference.height, pixels: pixels)
    }
}

/// Writes frames as PNGs under the repository's .build/frames, so they can be looked at.
enum FrameFiles {
    /// The repository root, found from this file's location: Metal, RenderTests, BentRoomTests, root.
    static let repositoryRoot: URL = {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<4 { url.deleteLastPathComponent() }
        return url
    }()

    static let directory = repositoryRoot.appendingPathComponent(".build/frames", isDirectory: true)

    /// Saves the Metal frame, the reference frame and the difference picture of one comparison.
    static func save(_ comparison: FrameComparison) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let diff = FrameMetrics.differenceImage(comparison.metal, comparison.reference, channel: MetalTolerance.channel)
        try writePNG(comparison.metal, to: directory.appendingPathComponent("\(comparison.name)-metal.png"))
        try writePNG(comparison.reference, to: directory.appendingPathComponent("\(comparison.name)-reference.png"))
        try writePNG(diff, to: directory.appendingPathComponent("\(comparison.name)-diff.png"))
    }

    static func writePNG(_ image: CasterImage, to url: URL) throws {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let provider = CGDataProvider(data: Data(image.pixels) as CFData),
              let picture = CGImage(width: image.width, height: image.height, bitsPerComponent: 8,
                                    bitsPerPixel: 32, bytesPerRow: image.width * 4,
                                    space: space,
                                    bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                                    provider: provider, decode: nil, shouldInterpolate: false,
                                    intent: .defaultIntent),
              let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else {
            throw MetalTestError.imageWriteFailed(url.lastPathComponent)
        }
        CGImageDestinationAddImage(destination, picture, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw MetalTestError.imageWriteFailed(url.lastPathComponent)
        }
    }
}

enum MetalTestError: Error {
    /// A frame could not be written as a PNG.
    case imageWriteFailed(String)
}

/// The Metal device for a test. Where there is none, the test is skipped, but on CI it fails.
func makeMetalDevice() throws -> MTLDevice {
    guard let device = MTLCreateSystemDefaultDevice() else {
        // CI must not pass by skipping: a runner without Metal is a broken runner.
        if ProcessInfo.processInfo.environment["CI"] != nil {
            throw NSError(domain: "MetalTestSupport", code: 1, userInfo: [NSLocalizedDescriptionKey:
                "no Metal device on a CI run, so the Metal tests cannot run"])
        }
        throw XCTSkip("no Metal device on this machine")
    }
    return device
}

/// The 1x renderer for a test, on the device `makeMetalDevice` gives.
func makeMetalRenderer() throws -> MetalRenderer {
    try MetalRenderer(device: makeMetalDevice(), meshes: SharedMeshes.shared)
}

#endif

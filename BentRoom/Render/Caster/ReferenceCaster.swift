import BentWorld

/// A slow, independent check on the wedge renderer. For every pixel it walks the pixel's ray
/// room by room through doorway openings, as light would travel, and it meets only the items
/// of the instance the ray is walking through. It never reads `DrawItem.clip` and it uses no
/// visibility or wedge code, so its frames can be compared with the renderer's.
public struct ReferenceCaster {
    private let meshes: any MeshSource
    private let graph: any RoomGraph
    /// The most doorways a ray may cross before it shows fog. Matches the renderer's limit
    /// (brief, section 5), where fog hides the cut-off.
    private let depthLimit: Int

    public init(meshes: any MeshSource, graph: any RoomGraph, depthLimit: Int) {
        self.meshes = meshes
        self.graph = graph
        self.depthLimit = depthLimit
    }

    /// Renders the scene at `width` by `height` pixels. Row 0 is the top row.
    public func render(_ scene: FrameScene, width: Int, height: Int) -> CasterImage {
        let prepared = CasterScene(scene, meshes: meshes, graph: graph, depthLimit: depthLimit)
        var pixels = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                // Pixel centres, mapped to -1...1 in both directions, with y pointing up.
                let ndcX = (Float(x) + 0.5) / Float(width) * 2 - 1
                let ndcY = 1 - (Float(y) + 0.5) / Float(height) * 2
                let linear = prepared.colour(ndcX: ndcX, ndcY: ndcY)
                let base = (y * width + x) * 4
                for channel in 0..<3 {
                    pixels[base + channel] = casterSRGBByte(linear[channel])
                }
            }
        }
        return CasterImage(width: width, height: height, pixels: pixels)
    }

    /// The linear RGB colour of the ray through one NDC position, for tests.
    public func colour(of scene: FrameScene, ndcX: Float, ndcY: Float) -> SIMD3<Float> {
        CasterScene(scene, meshes: meshes, graph: graph, depthLimit: depthLimit)
            .colour(ndcX: ndcX, ndcY: ndcY)
    }
}

#if canImport(Metal) && canImport(CoreVideo)

import BentAR
import BentRender
@testable import BentUI
import BentWorld
import CoreVideo
import Metal
import XCTest

/// The stage's frames, read back from the GPU and checked for what a player would see.
@MainActor
final class StageTests: XCTestCase {
    private var harness: StageHarness!
    private var stage: StageRenderer!

    override func setUp() async throws {
        harness = try StageHarness()
        stage = try StageRenderer(device: harness.device)
    }

    private func camera(_ frame: CVPixelBuffer, transform: CGAffineTransform = .identity,
                        mirrored: Bool = false) -> StageContent {
        var content = StageContent(backdrop: .camera(frame, displayTransform: transform))
        content.backdropMirrored = mirrored
        return content
    }

    /// A camera frame with a red left half and a blue right half.
    private func halvesFrame() throws -> CVPixelBuffer {
        let half = StageTestScenes.imageSize / 2
        return try makeCameraFrame { x, _ in x < half ? (1, 0, 0) : (0, 0, 1) }
    }

    /// A camera frame in four quadrants: top left red, top right green, bottom left blue, bottom right white.
    private func quadrantsFrame() throws -> CVPixelBuffer {
        let half = StageTestScenes.imageSize / 2
        return try makeCameraFrame { x, y in
            switch (x < half, y < half) {
            case (true, true): return (1, 0, 0)
            case (false, true): return (0, 1, 0)
            case (true, false): return (0, 0, 1)
            case (false, false): return (1, 1, 1)
            }
        }
    }

    /// The sRGB colour at a fraction of the frame, as (x, y) in 0 to 1 with the origin at the top left.
    private func sample(_ picture: StagePicture, _ x: Double, _ y: Double) -> (r: Int, g: Int, b: Int) {
        picture.srgb(Int(x * Double(picture.width)), Int(y * Double(picture.height)))
    }

    private func assertNear(_ actual: (r: Int, g: Int, b: Int), red: Int, green: Int, blue: Int,
                            _ message: String, file: StaticString = #filePath, line: UInt = #line) {
        let tolerance = 6
        XCTAssertLessThanOrEqual(abs(actual.r - red), tolerance, message, file: file, line: line)
        XCTAssertLessThanOrEqual(abs(actual.g - green), tolerance, message, file: file, line: line)
        XCTAssertLessThanOrEqual(abs(actual.b - blue), tolerance, message, file: file, line: line)
    }

    // MARK: - Camera backdrop

    func testCameraLeftHalfIsRedAndRightHalfIsBlue() async throws {
        let picture = try harness.render(stage, camera(try halvesFrame()))
        assertNear(sample(picture, 0.25, 0.5), red: 255, green: 0, blue: 0, "left half")
        assertNear(sample(picture, 0.75, 0.5), red: 0, green: 0, blue: 255, "right half")
    }

    func testMirroringSwapsTheHalves() async throws {
        let picture = try harness.render(stage, camera(try halvesFrame(), mirrored: true))
        assertNear(sample(picture, 0.25, 0.5), red: 0, green: 0, blue: 255, "left half when mirrored")
        assertNear(sample(picture, 0.75, 0.5), red: 255, green: 0, blue: 0, "right half when mirrored")
    }

    /// A portrait phone: the camera image is landscape, so its left edge runs along the top of the view.
    /// This transform maps image (u, v) to view (1 - v, u), which is what a portrait display transform does.
    private var portrait: CGAffineTransform {
        CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: 1, ty: 0)
    }

    func testPortraitTransformPutsTheLeftHalfAtTheTop() async throws {
        let picture = try harness.render(stage, camera(try halvesFrame(), transform: portrait))
        assertNear(sample(picture, 0.5, 0.25), red: 255, green: 0, blue: 0, "top after a portrait turn")
        assertNear(sample(picture, 0.5, 0.75), red: 0, green: 0, blue: 255, "bottom after a portrait turn")
    }

    /// The mirror flips the view's x before the inverse display transform. Under the portrait turn the
    /// view's x selects the image's rows, so the flip changes which quadrant lands where.
    func testMirrorIsAppliedBeforeThePortraitTurn() async throws {
        let picture = try harness.render(stage, camera(try quadrantsFrame(), transform: portrait, mirrored: true))
        assertNear(sample(picture, 0.25, 0.25), red: 255, green: 0, blue: 0, "top left")
        assertNear(sample(picture, 0.75, 0.25), red: 0, green: 0, blue: 255, "top right")
        assertNear(sample(picture, 0.25, 0.75), red: 0, green: 255, blue: 0, "bottom left")
        assertNear(sample(picture, 0.75, 0.75), red: 255, green: 255, blue: 255, "bottom right")
    }

    func testPlainBackdropIsMidGrey() async throws {
        let picture = try harness.render(stage, StageContent(backdrop: .plain))
        assertNear(sample(picture, 0.5, 0.5), red: 128, green: 128, blue: 128, "plain backdrop")
    }

    // MARK: - Scene over the backdrop

    func testSceneOpacityZeroShowsTheBackdropAlone() async throws {
        let frame = try halvesFrame()
        let alone = try harness.render(stage, camera(frame))
        var faded = camera(frame)
        faded.scene = StageTestScenes.scene()
        faded.sceneOpacity = 0
        let picture = try harness.render(stage, faded)
        XCTAssertLessThanOrEqual(picture.maxDifference(alone), 1, "opacity 0 must equal the backdrop alone")
    }

    /// At full opacity the stage's picture of the scene is the same as `MetalRenderer`'s own, at the same sample count.
    func testSceneOpacityOneMatchesTheMetalRenderer() async throws {
        let scene = StageTestScenes.scene()
        var content = camera(try halvesFrame())
        content.scene = scene
        let picture = try harness.render(stage, content)
        let metal = try MetalRenderer(device: harness.device, meshes: StandardMeshes(layout: StageTestScenes.layout),
                                      sampleCount: StageRenderer.appSampleCount)
        let reference = try metal.renderOffscreen(scene, width: StageTestScenes.frameSize,
                                                  height: StageTestScenes.frameSize)
        var worst = 0
        for y in 0..<picture.height {
            for x in 0..<picture.width {
                let stageColour = picture.srgb(x, y)
                let index = (y * reference.width + x) * 4
                let metalColour = (Int(reference.pixels[index]), Int(reference.pixels[index + 1]),
                                   Int(reference.pixels[index + 2]))
                worst = max(worst, abs(stageColour.r - metalColour.0), abs(stageColour.g - metalColour.1),
                            abs(stageColour.b - metalColour.2))
            }
        }
        XCTAssertLessThanOrEqual(worst, StageTestScenes.matchTolerance, "largest difference from MetalRenderer")
    }

    /// Half opacity is an even mix in linear light, so it is not the mid point of the sRGB bytes.
    func testHalfOpacityMixesInLinearLight() async throws {
        var content = StageContent(backdrop: .plain)
        content.scene = StageTestScenes.scene()
        let full = try harness.render(stage, content)
        content.sceneOpacity = 0.5
        let half = try harness.render(stage, content)
        let backdrop = Double(StageRenderer.plainBackdropLinear.x)
        for (x, y) in [(64, 64), (128, 100), (200, 180)] {
            let scene = full.srgb(x, y)
            let mixed = half.srgb(x, y)
            for (channel, value) in [(mixed.r, scene.r), (mixed.g, scene.g), (mixed.b, scene.b)] {
                let expected = linearToSRGB(0.5 * backdrop + 0.5 * srgbToLinear(Double(value) / 255)) * 255
                XCTAssertLessThanOrEqual(abs(Double(channel) - expected), 2, "pixel \(x), \(y)")
            }
        }
    }

    // MARK: - Floor grid

    /// The grid's camera stands south of a 2 by 2 play area of 1 m cells, looking north.
    private func gridCamera() -> Camera {
        Camera(eye: SIMD3(Float(1.0), 1.4, -Float(-1.5)),
               view: StageTestScenes.view(eye: Vec2(1.0, -1.5), headingDegrees: 90, height: 1.4),
               projection: StageTestScenes.projection())
    }

    private func gridContent() -> StageContent {
        let area = PlayArea(grid: PlayGrid(columns: 2, rows: 2), cellSize: 1)
        var content = StageContent(backdrop: .plain)
        content.floorGrid = StageContent.FloorGrid(area: area, camera: gridCamera())
        return content
    }

    /// Where a floor point (plan metres) lands in the frame, in pixels from the top left.
    private func project(_ plan: Vec2, _ camera: Camera, size: Int) -> (x: Int, y: Int) {
        let world = SIMD4<Float>(Float(plan.x), 0, -Float(plan.y), 1)
        let clip = Mat4.perspective(verticalFieldOfView: StageTestScenes.fieldOfView, aspect: 1,
                                    near: StageTestScenes.near, far: StageTestScenes.far) * camera.view * world
        let ndc = SIMD2(clip.x, clip.y) / clip.w
        return (Int((ndc.x + 1) / 2 * Float(size)), Int((1 - ndc.y) / 2 * Float(size)))
    }

    /// The brightest and darkest sRGB red channels in a 5 by 5 window around a pixel.
    private func window(_ picture: StagePicture, _ x: Int, _ y: Int) -> (lightest: Int, darkest: Int) {
        var values: [Int] = []
        for dy in -2...2 {
            for dx in -2...2 {
                let px = min(max(x + dx, 0), picture.width - 1)
                let py = min(max(y + dy, 0), picture.height - 1)
                values.append(picture.srgb(px, py).r)
            }
        }
        return (values.max() ?? 0, values.min() ?? 0)
    }

    func testGridLinesAreDrawnWhereTheirFloorPointsProject() async throws {
        let content = gridContent()
        let picture = try harness.render(stage, content)
        let camera = content.floorGrid!.camera
        let size = StageTestScenes.frameSize
        // A point on the cell line x = 1 m, and one midway between the lines.
        let onLine = project(Vec2(1.0, 0.5), camera, size: size)
        let between = project(Vec2(0.5, 0.5), camera, size: size)
        let onLineWindow = window(picture, onLine.x, onLine.y)
        XCTAssertGreaterThan(onLineWindow.lightest, 200, "a light line where the cell line projects")
        let betweenWindow = window(picture, between.x, between.y)
        XCTAssertLessThan(betweenWindow.lightest, 150, "no line between the cell lines")
        XCTAssertGreaterThan(betweenWindow.darkest, 100, "no dark edge between the cell lines")
    }

    /// With the eye inside the area, the strips behind the eye are clipped and the line ahead is drawn.
    /// The camera tilts down steeply, so that floor just ahead is in view.
    func testGridDrawsWithTheCameraInsideTheArea() async throws {
        var content = StageContent(backdrop: .plain)
        let area = PlayArea(grid: PlayGrid(columns: 2, rows: 2), cellSize: 1)
        let camera = Camera(eye: SIMD3(Float(0.5), 1.4, -Float(0.5)),
                            view: StageTestScenes.view(eye: Vec2(0.5, 0.5), headingDegrees: 90, height: 1.4,
                                                       pitch: -0.9),
                            projection: StageTestScenes.projection())
        content.floorGrid = StageContent.FloorGrid(area: area, camera: camera)
        let picture = try harness.render(stage, content)
        let ahead = project(Vec2(1.0, 0.8), camera, size: StageTestScenes.frameSize)
        XCTAssertGreaterThan(window(picture, ahead.x, ahead.y).lightest, 200, "the line ahead is drawn")
    }

    /// A walked path is drawn on the floor where its points project, whether or not there is a grid.
    func testWalkedPathIsDrawnWhereItsPointsProject() async throws {
        let camera = gridCamera()
        var content = StageContent(backdrop: .plain)
        content.walkedPath = StageContent.WalkedPath(
            points: [Vec2(0.5, 0.5), Vec2(1.5, 0.5), Vec2(1.5, 1.5)], camera: camera)
        let picture = try harness.render(stage, content)
        let size = StageTestScenes.frameSize
        let onPath = project(Vec2(1.0, 0.5), camera, size: size)
        let offPath = project(Vec2(0.5, 1.2), camera, size: size)
        XCTAssertGreaterThan(window(picture, onPath.x, onPath.y).lightest, 200, "a light line where the path projects")
        XCTAssertLessThan(window(picture, offPath.x, offPath.y).lightest, 150, "no line off the path")
    }

    /// A path of several hundred points has more vertices than `setVertexBytes` takes, so it is drawn from a buffer.
    func testLongWalkedPathIsDrawnFromItsVertices() async throws {
        let camera = gridCamera()
        let points = (0...300).map { index in
            let t = Double(index) / 300
            return Vec2(0.2 + 1.6 * t, 1.0 + 0.6 * sin(20 * t))
        }
        var content = StageContent(backdrop: .plain)
        content.walkedPath = StageContent.WalkedPath(points: points, camera: camera)
        let picture = try harness.render(stage, content)
        let middle = project(points[150], camera, size: StageTestScenes.frameSize)
        XCTAssertGreaterThan(window(picture, middle.x, middle.y).lightest, 200, "the long path is drawn")
    }

    /// Nothing is drawn for a path of fewer than two points, and a repeated point adds no segment of its own.
    func testShortOrRepeatedPathDrawsOnlyItsSegments() async throws {
        let camera = gridCamera()
        let blank = try harness.render(stage, StageContent(backdrop: .plain))
        for points in [[], [Vec2(1.0, 0.5)], [Vec2(1.0, 0.5), Vec2(1.0, 0.5)]] {
            var content = StageContent(backdrop: .plain)
            content.walkedPath = StageContent.WalkedPath(points: points, camera: camera)
            let picture = try harness.render(stage, content)
            XCTAssertEqual(picture.maxDifference(blank), 0, "\(points.count) points draw nothing")
        }
        var repeated = StageContent(backdrop: .plain)
        repeated.walkedPath = StageContent.WalkedPath(
            points: [Vec2(0.5, 0.5), Vec2(0.5, 0.5), Vec2(1.5, 0.5)], camera: camera)
        let picture = try harness.render(stage, repeated)
        let middle = project(Vec2(1.0, 0.5), camera, size: StageTestScenes.frameSize)
        XCTAssertGreaterThan(window(picture, middle.x, middle.y).lightest, 200, "the segment after a repeat is drawn")
    }

    // MARK: - Held item

    private let tileSide = Int(StageRenderer.tileSide)
    private let frameWidth = 400
    private let frameHeight = 600

    /// The tile's pixel rectangle in a frame of the test size, at scale 1, from the top left.
    private func tileOrigin() -> (x: Int, y: Int) {
        (Int(StageRenderer.tileLeft), frameHeight - Int(StageRenderer.tileBottom) - tileSide)
    }

    private func heldKeyContent() -> StageContent {
        var content = StageContent(backdrop: .plain)
        content.heldItem = PropKeys.key
        return content
    }

    /// Whether a pixel is the prop's orange: red well above blue.
    private func isProp(_ colour: (r: Int, g: Int, b: Int)) -> Bool {
        colour.r - colour.b > 90
    }

    /// Whether any pixel in a square of `radius` around (x, y) is the prop's orange.
    private func propNear(_ picture: StagePicture, _ x: Int, _ y: Int, radius: Int) -> Bool {
        for dy in -radius...radius {
            for dx in -radius...radius where isProp(picture.srgb(x + dx, y + dy)) {
                return true
            }
        }
        return false
    }

    /// Where the key is, in the tile: scale and centre from the tile's geometry. Key metres map to tile pixels
    /// through a field of view that fits the key's 0.24 m length in `StageRenderer.itemFill` of the tile.
    private func tilePoint(x metres: Float, z: Float, origin: (x: Int, y: Int)) -> (x: Int, y: Int) {
        let pixelsPerMetre = Float(tileSide) / 2 / (0.12 / StageRenderer.itemFill)
        let centreX = Float(origin.x) + Float(tileSide) / 2
        let centreY = Float(origin.y) + Float(tileSide) / 2
        return (Int(centreX + metres * pixelsPerMetre), Int(centreY + z * pixelsPerMetre))
    }

    func testHeldKeyAppearsInTheBottomLeftCorner() async throws {
        let picture = try harness.render(stage, heldKeyContent(), width: frameWidth, height: frameHeight)
        var inTile = 0
        var outsideTile = 0
        for y in 0..<frameHeight {
            for x in 0..<frameWidth where isProp(picture.srgb(x, y)) {
                if x < frameWidth / 2 && y > frameHeight / 2 { inTile += 1 } else { outsideTile += 1 }
            }
        }
        XCTAssertGreaterThan(inTile, 500, "the key is in the bottom left")
        XCTAssertEqual(outsideTile, 0, "nothing orange outside the bottom left")
    }

    /// The key's teeth point north, which is up in the tile. The tooth at x = 0.084 m is orange and its
    /// reflection to the south is the paper colour, so a mirrored key fails here.
    func testKeyTeethPointUpTheTile() async throws {
        let picture = try harness.render(stage, heldKeyContent(), width: frameWidth, height: frameHeight)
        let origin = tileOrigin()
        let tooth = tilePoint(x: 0.084, z: -0.015, origin: origin)
        let reflected = tilePoint(x: 0.084, z: 0.015, origin: origin)
        XCTAssertTrue(propNear(picture, tooth.x, tooth.y, radius: 1), "a tooth above the shaft")
        XCTAssertFalse(propNear(picture, reflected.x, reflected.y, radius: 2), "no tooth below the shaft")
    }

    /// The tile is the same whether or not the scene it sits over is mirrored, because the item is never mirrored.
    func testHeldTileIsTheSameWhetherTheSceneIsMirrored() async throws {
        var plain = StageContent(backdrop: .plain)
        plain.scene = StageTestScenes.scene(eye: Vec2(0.15, -0.1), headingDegrees: 20)
        plain.heldItem = PropKeys.key
        var mirrored = plain
        mirrored.scene = StageTestScenes.scene(eye: Vec2(0.15, -0.1), headingDegrees: 20,
                                               pose: D4(quarterTurns: 0, mirrored: true))
        let first = try harness.render(stage, plain, width: frameWidth, height: frameHeight)
        let second = try harness.render(stage, mirrored, width: frameWidth, height: frameHeight)
        let origin = tileOrigin()
        // The corners are rounded, so the scene shows through them: compare inside the corner radius.
        let inset = Int(StageRenderer.tileCornerRadius)
        var worst = 0
        for y in (origin.y + inset)..<(origin.y + tileSide - inset) {
            for x in (origin.x + inset)..<(origin.x + tileSide - inset) {
                let a = first.srgb(x, y)
                let b = second.srgb(x, y)
                worst = max(worst, abs(a.r - b.r), abs(a.g - b.g), abs(a.b - b.b))
            }
        }
        XCTAssertLessThanOrEqual(worst, StageTestScenes.matchTolerance, "the tile must not depend on the scene")
    }

    /// Only the tile changes when the item changes: the key has no tile when nothing is held.
    func testNothingHeldDrawsNoTile() async throws {
        let picture = try harness.render(stage, StageContent(backdrop: .plain), width: frameWidth, height: frameHeight)
        XCTAssertEqual(picture.bytes.count, frameWidth * frameHeight * 4)
        var orange = 0
        var offBackdrop = 0
        for y in 0..<frameHeight {
            for x in 0..<frameWidth {
                let colour = picture.srgb(x, y)
                if isProp(colour) { orange += 1 }
                // With nothing held, every pixel is the plain backdrop.
                if abs(colour.r - 128) > 6 || abs(colour.g - 128) > 6 || abs(colour.b - 128) > 6 { offBackdrop += 1 }
            }
        }
        XCTAssertEqual(orange, 0)
        XCTAssertEqual(offBackdrop, 0, "nothing else is drawn over the plain backdrop")
    }

    /// The held tile is drawn once, and again only when its key, its size or the item meshes change.
    func testHeldTileIsDrawnOnlyWhenItsInputsChange() async throws {
        let first = try harness.render(stage, heldKeyContent(), width: frameWidth, height: frameHeight)
        XCTAssertEqual(stage.tileDraws, 1, "the first frame draws the tile")
        let second = try harness.render(stage, heldKeyContent(), width: frameWidth, height: frameHeight)
        XCTAssertEqual(stage.tileDraws, 1, "an unchanged tile is not drawn again")
        XCTAssertEqual(second.maxDifference(first), 0, "and the frame still shows the key")

        stage.scale = 2
        _ = try harness.render(stage, heldKeyContent(), width: frameWidth, height: frameHeight)
        XCTAssertEqual(stage.tileDraws, 2, "a new scale changes the tile's size")
        stage.scale = 1

        var lantern = StageContent(backdrop: .plain)
        lantern.heldItem = PropKeys.lantern
        _ = try harness.render(stage, lantern, width: frameWidth, height: frameHeight)
        XCTAssertEqual(stage.tileDraws, 3, "a new key")

        try await stage.prepare(layout: StageTestScenes.layout, meshes: [PropKeys.lantern])
        _ = try harness.render(stage, lantern, width: frameWidth, height: frameHeight)
        XCTAssertEqual(stage.tileDraws, 4, "new item meshes from prepare")
        _ = try harness.render(stage, lantern, width: frameWidth, height: frameHeight)
        XCTAssertEqual(stage.tileDraws, 4, "and then the tile is still kept")
    }

    // MARK: - Layouts

    /// Frames for a second layout match frames from a fresh renderer, after the first layout has been drawn.
    func testLayoutChangeBetweenFramesMatchesAFreshRenderer() async throws {
        let frame = try halvesFrame()
        var first = camera(frame)
        first.scene = StageTestScenes.scene(layout: RoomLayout(roomSize: 1.2))
        _ = try harness.render(stage, first)
        var second = camera(frame)
        second.scene = StageTestScenes.scene(layout: RoomLayout(roomSize: 1.0))
        let afterChange = try harness.render(stage, second)
        let fresh = try StageRenderer(device: harness.device)
        let expected = try harness.render(fresh, second)
        XCTAssertLessThanOrEqual(afterChange.maxDifference(expected), StageTestScenes.matchTolerance)
    }
}

#endif

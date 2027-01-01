import BentRender
import BentWorld
import XCTest

final class SceneCullingTests: XCTestCase {
    /// Frames per level in the picture comparison. Each is rendered twice by the slow reference caster.
    private let framesPerLevel = 12
    private let width = 16
    private let height = 16

    /// The camera for a fixed eye, heading and pitch, with the test's field of view.
    private func input(_ setup: LevelSetup, eye: SIMD3<Float>, heading: Float, pitch: Float,
                       cullsOutsideView: Bool = true) -> SceneInput {
        SceneInput(graph: setup.graph, state: PlayerState(room: setup.graph.start, cell: GridCell(x: 0, y: 0)),
                   grid: setup.grid, layout: setup.layout, looks: setup.looks,
                   cameraToScene: .translation(eye) * .rotationY(heading) * .rotationX(pitch),
                   projection: .perspective(verticalFieldOfView: RandomView.verticalFieldOfView, aspect: 0.6,
                                            near: 0.01, far: 30),
                   cullsOutsideView: cullsOutsideView)
    }

    /// The plan-view angle, in radians, that a fan spans.
    private func width(of fan: Wedge) -> Double {
        guard case let .sector(right, left) = fan else { return 2 * Double.pi }
        return atan2(right.cross(left), right.dot(left))
    }

    /// Over seeded random views in all three levels, the reference caster draws exactly the same picture
    /// with culling as without it, and culling removes instances in many of them.
    func testCulledAndUnculledFramesRenderIdentically() {
        var totalCompared = 0
        var totalMismatched = 0
        var totalWithout = 0
        var totalWith = 0
        for setup in LevelSetup.all() {
            var rng = SplitMix64(seed: 2027)
            let caster = ReferenceCaster(meshes: setup.meshSource(), graph: setup.graph,
                                         depthLimit: Visibility.defaultDepthLimit)
            var levelMismatched = 0
            var levelWithout = 0
            var levelWith = 0
            for _ in 0..<framesPerLevel {
                let culled = randomInput(setup, using: &rng)
                var unculled = culled
                unculled.cullsOutsideView = false
                let withCulling = SceneBuilder.scene(culled)
                let withoutCulling = SceneBuilder.scene(unculled)
                levelWith += withCulling.items.count
                levelWithout += withoutCulling.items.count

                let pictureWith = caster.render(withCulling, width: width, height: height)
                let pictureWithout = caster.render(withoutCulling, width: width, height: height)
                totalCompared += 1
                if pictureWith.pixels != pictureWithout.pixels {
                    levelMismatched += 1
                }
            }
            print("Culling \(setup.name): \(levelWithout) draws without, \(levelWith) with, "
                + "\(levelMismatched) of \(framesPerLevel) frames differ")
            totalMismatched += levelMismatched
            totalWithout += levelWithout
            totalWith += levelWith
            XCTAssertEqual(levelMismatched, 0, "\(setup.name): culling changed the picture", file: #filePath)
        }
        print("Culling total: \(totalWithout) draws without, \(totalWith) with, "
            + "\(totalMismatched) of \(totalCompared) frames differ")
        XCTAssertLessThan(totalWith, totalWithout, "the random views should include some culled instances")
    }

    /// A camera that faces away from most of its neighbours, with culling on, draws fewer instances than
    /// without it, and the eye's own room is still drawn.
    func testCullingDropsInstancesOutsideTheViewButNeverTheEyesOwnRoom() {
        let setup = LevelSetup.all()[0]
        let eye = SIMD3<Float>(0, 1.4, 0)
        // A heading of π faces plan south, so the east, west and north neighbours lie off to the side.
        let culled = SceneBuilder.scene(input(setup, eye: eye, heading: .pi, pitch: 0))
        let unculled = SceneBuilder.scene(input(setup, eye: eye, heading: .pi, pitch: 0, cullsOutsideView: false))
        XCTAssertLessThan(culled.items.count, unculled.items.count)
        XCTAssertTrue(culled.items.contains { $0.placement == Placement.identity && $0.room == setup.graph.start })
    }

    /// Past the pitch limit the camera's plan-view fan is not a sound bound, so culling is off: the scene
    /// is the same as without culling, whichever way the camera looks.
    func testCullingIsOffWhenTheCameraLooksTooSteeplyUpOrDown() {
        let setup = LevelSetup.all()[0]
        let eye = SIMD3<Float>(0, 1.4, 0)
        for degrees: Float in [61, -61, 89, -89] {
            let pitch = degrees * .pi / 180
            let steep = input(setup, eye: eye, heading: 0.3, pitch: pitch)
            XCTAssertNil(SceneBuilder.viewFan(cameraToScene: steep.cameraToScene, projection: steep.projection),
                         "pitch \(degrees) degrees should turn culling off")
            var unculled = steep
            unculled.cullsOutsideView = false
            XCTAssertEqual(SceneBuilder.scene(steep).items, SceneBuilder.scene(unculled).items)
        }
        // Below the limit the fan widens with pitch, so a steep but legal pitch can still give a fan.
        let gentle = input(setup, eye: eye, heading: 0.3, pitch: 40 * .pi / 180)
        XCTAssertNotNil(SceneBuilder.viewFan(cameraToScene: gentle.cameraToScene, projection: gentle.projection))
    }

    /// The fan is the camera's horizontal field of view plus the margin. Pitching up widens it, so that the
    /// bound holds at any pitch within the limit, and at zero pitch it is the field of view plus the margin.
    func testFanIsTheHorizontalFieldOfViewPlusAMarginAndWidensWithPitch() {
        let setup = LevelSetup.all()[0]
        let eye = SIMD3<Float>(0, 1.4, 0)
        let level = input(setup, eye: eye, heading: 0, pitch: 0)
        let flat = SceneBuilder.viewFan(cameraToScene: level.cameraToScene, projection: level.projection)
        // Horizontal half field of view: tan = aspect * tan(vertical / 2).
        let halfHorizontal = atan(Double(0.6) * tan(Double(RandomView.verticalFieldOfView) / 2))
        let expected = 2 * (halfHorizontal + SceneBuilder.cullingMarginRadians)
        XCTAssertEqual(width(of: flat ?? .full), expected, accuracy: 1e-4)

        let tilted = input(setup, eye: eye, heading: 0, pitch: 50 * .pi / 180)
        let widened = SceneBuilder.viewFan(cameraToScene: tilted.cameraToScene, projection: tilted.projection)
        XCTAssertGreaterThan(width(of: widened ?? .full), width(of: flat ?? .full))
    }
}

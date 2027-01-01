import BentAR
import BentLevels
import BentRender
import BentWorld
import XCTest

/// How much culling cuts the draws and triangles of the scripted runs, the same frames that the
/// simulator walks. Each sampled frame is built twice, with and without culling.
final class SceneCullingScriptedTests: XCTestCase {
    /// The scripted camera's height, in metres: a phone held at chest height, as `bentframes` uses.
    private let eyeHeight: Float = 1.45
    /// The portrait aspect ratio of the phone's screen, 9 by 16.
    private let aspect: Float = 9.0 / 16.0
    /// Every this many script steps is one sampled frame. Keeps the test quick, and covers every stretch of the run.
    private let sampleStride = 10
    /// The smallest factor by which culling must cut the draws of the scripted runs in total.
    private let requiredReduction = 2.5

    /// What one set of frames costs: the instances drawn, their triangles, and the most drawn in one frame.
    private struct Tally {
        var draws = 0
        var triangles = 0
        var largestFrame = 0

        mutating func add(_ scene: FrameScene, triangles sceneTriangles: Int) {
            draws += scene.items.count
            triangles += sceneTriangles
            largestFrame = max(largestFrame, scene.items.count)
        }
    }

    func testCullingCutsTheScriptedDrawsAndTrianglesByAtLeastTwoAndAHalf() {
        var without = Tally()
        var with = Tally()
        let runs: [(level: LevelKind, area: PlayArea)] = [(.loop, twoByTwo), (.flip, twoByTwo), (.bent, bentArea)]
        for run in runs {
            let script = ScriptedPlayer.script(for: run.level, area: run.area)
            let frames = ScriptRunner.run(script, level: run.level, area: run.area)
            let session = GameSession(level: run.level, area: run.area, mode: .story)
            let meshes = StandardMeshes(layout: run.area.layout)
            var triangleCounts: [MeshKey: Int] = [:]
            var levelWithout = Tally()
            var levelWith = Tally()
            for index in stride(from: 0, to: min(script.count, frames.count), by: sampleStride) {
                let step = script[index]
                let frame = frames[index]
                let local = step.position - run.area.centre(of: frame.safety.state.cell)
                let yaw = Float(atan2(step.heading.y, step.heading.x))
                var input = SceneInput(graph: session.graph, state: frame.safety.state, grid: run.area.grid,
                                       layout: run.area.layout, looks: session.looks, props: frame.props,
                                       cameraToScene: .translation(SIMD3(Float(local.x), eyeHeight, Float(-local.y)))
                                           * .rotationY(yaw - .pi / 2),
                                       projection: .perspective(verticalFieldOfView: 60 * .pi / 180, aspect: aspect,
                                                                near: 0.01, far: 30))
                let culled = SceneBuilder.scene(input)
                input.cullsOutsideView = false
                let unculled = SceneBuilder.scene(input)
                for (scene, isCulled) in [(unculled, false), (culled, true)] {
                    var triangles = 0
                    for item in scene.items {
                        if triangleCounts[item.mesh] == nil {
                            triangleCounts[item.mesh] = meshes.mesh(for: item.mesh).indices.count / 3
                        }
                        triangles += triangleCounts[item.mesh]!
                    }
                    if isCulled {
                        levelWith.add(scene, triangles: triangles)
                    } else {
                        levelWithout.add(scene, triangles: triangles)
                    }
                }
            }
            print("Scripted \(run.level): draws \(levelWithout.draws) without culling, \(levelWith.draws) with; "
                + "triangles \(levelWithout.triangles) without, \(levelWith.triangles) with; "
                + "largest frame \(levelWithout.largestFrame) without, \(levelWith.largestFrame) with")
            XCTAssertLessThan(levelWith.draws, levelWithout.draws, "\(run.level): culling removed nothing")
            without.draws += levelWithout.draws
            without.triangles += levelWithout.triangles
            without.largestFrame = max(without.largestFrame, levelWithout.largestFrame)
            with.draws += levelWith.draws
            with.triangles += levelWith.triangles
            with.largestFrame = max(with.largestFrame, levelWith.largestFrame)
        }
        let drawRatio = Double(without.draws) / Double(with.draws)
        let triangleRatio = Double(without.triangles) / Double(with.triangles)
        print("Scripted total: draws \(without.draws) to \(with.draws) (\(drawRatio) times fewer), "
            + "triangles \(without.triangles) to \(with.triangles) (\(triangleRatio) times fewer), "
            + "largest frame \(without.largestFrame) to \(with.largestFrame)")
        XCTAssertGreaterThanOrEqual(drawRatio, requiredReduction)
        XCTAssertGreaterThanOrEqual(triangleRatio, requiredReduction)
    }
}

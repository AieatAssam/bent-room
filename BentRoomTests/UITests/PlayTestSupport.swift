import BentAR
import BentLevels
import BentRender
import BentUI
import BentWorld
import XCTest

/// A camera pose at `plan` (metres), `height` above the device origin, turned to face `heading`
/// (radians, 0 is plan east) and tipped `tiltDown` radians below level. The default faces north, as a phone held
/// in front of the player does.
func cameraPose(_ plan: Vec2, time: Double, height: Float = 1.4, tracking: TrackingQuality = .normal,
          heading: Double = .pi / 2, tiltDown: Double = 0) -> PoseFrame {
    let camera = Mat4.translation(SIMD3(Float(plan.x), height, Float(-plan.y)))
        * Mat4.rotationY(Float(heading - .pi / 2)) * Mat4.rotationX(Float(-tiltDown))
    return PoseFrame(time: time, cameraToDevice: camera, tracking: tracking)
}

/// Poses along a straight walk from `start` to `end` at `speed` metres a second, one per 60th of a second,
/// starting at `startTime`. The first pose is at `start`.
func walk(from start: Vec2, to end: Vec2, speed: Double, startTime: Double = 0,
          tracking: TrackingQuality = .normal) -> [PoseFrame] {
    let length = (end - start).length
    let count = max(Int((length / speed * 60).rounded()), 1)
    let heading = atan2(end.y - start.y, end.x - start.x)
    return (0...count).map { i in
        let fraction = Double(i) / Double(count)
        let plan = start + (end - start) * fraction
        return cameraPose(plan, time: startTime + Double(i) / 60, tracking: tracking, heading: heading)
    }
}

/// Poses along straight legs through `points` at `speed` metres a second, one per 60th of a second, starting
/// at `startTime` on the first point. Each leg starts where the last one ended, so no pose jumps.
func walk(through points: [Vec2], speed: Double, startTime: Double = 0,
          tracking: TrackingQuality = .normal) -> [PoseFrame] {
    var poses: [PoseFrame] = []
    var time = startTime
    for (start, end) in zip(points, points.dropFirst()) {
        let leg = walk(from: start, to: end, speed: speed, startTime: time, tracking: tracking)
        poses += poses.isEmpty ? leg : Array(leg.dropFirst())
        time = leg.last!.time
    }
    return poses
}

/// The 2 by 2 grid of loop and flip, with 1.2 m cells, in play coordinates.
let loopArea = PlayArea(grid: PlayGrid(columns: 2, rows: 2), cellSize: 1.2)

/// Compares two vectors to within `accuracy`.
func assertVector(_ actual: SIMD3<Float>, _ expected: SIMD3<Float>, accuracy: Float = 1e-4,
                  file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertEqual(actual.x, expected.x, accuracy: accuracy, file: file, line: line)
    XCTAssertEqual(actual.y, expected.y, accuracy: accuracy, file: file, line: line)
    XCTAssertEqual(actual.z, expected.z, accuracy: accuracy, file: file, line: line)
}

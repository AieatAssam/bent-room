import BentAR
import BentWorld
import XCTest

extension PoseFrame {
    /// A camera at head height over the plan point `plan`, looking in the −z direction.
    /// The height is arbitrary, because only the plan position matters to the safety rules.
    static func at(_ plan: Vec2, time: Double, tracking: TrackingQuality = .normal) -> PoseFrame {
        PoseFrame(time: time,
                  cameraToDevice: .translation(SIMD3(Float(plan.x), 1.5, Float(-plan.y))),
                  tracking: tracking)
    }
}

/// Compares two matrices column by column. Matrices are Float, so the tolerance is 1e-5.
func assertMatrix(_ actual: Mat4, _ expected: Mat4, file: StaticString = #filePath, line: UInt = #line) {
    for (a, e) in zip(actual.columns, expected.columns) {
        for i in 0..<4 where abs(a[i] - e[i]) > 1e-5 {
            XCTFail("matrix mismatch: got \(actual.columns), expected \(expected.columns)", file: file, line: line)
            return
        }
    }
}

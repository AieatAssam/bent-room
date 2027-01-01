#if os(iOS)
import BentAR
import CoreGraphics
import MetalKit
import os
import UIKit

/// Writes what the camera, the screen and the device say about each other, once a second, for a launch with
/// `-cameraReport`. The simulator has no camera, so a wrong picture can only be explained by these numbers
/// from a real device. Nothing is written without the argument.
@MainActor
public final class CameraReport {
    public static let launchArgument = "-cameraReport"

    /// The report under way, or nil in a normal launch.
    static var active: CameraReport?

    private static let log = Logger(subsystem: "BentRoom", category: "cameraReport")
    /// Seconds between two reports.
    private static let interval = 1.0

    private let lines: @MainActor (CGSize) -> [String]
    private var lastTime = -Double.infinity

    /// Starts reporting. `lines` gives the camera's own numbers for a view of the given size.
    public static func start(lines: @escaping @MainActor (CGSize) -> [String]) {
        UIDevice.current.beginGeneratingDeviceOrientationNotifications()
        active = CameraReport(lines: lines)
    }

    private init(lines: @escaping @MainActor (CGSize) -> [String]) {
        self.lines = lines
    }

    /// Called for each frame the stage draws.
    func frameDrawn(in view: MTKView) {
        let now = CACurrentMediaTime()
        guard now - lastTime >= CameraReport.interval else { return }
        lastTime = now
        let scene = view.window?.windowScene
        var all = ["view bounds \(view.bounds.size) drawable \(view.drawableSize) scale \(view.contentScaleFactor)",
                   "window \(view.window?.bounds.size ?? .zero) screen \(scene?.screen.bounds.size ?? .zero)",
                   "interface orientation \(scene?.interfaceOrientation.rawValue ?? -1)"
                       + " device orientation \(UIDevice.current.orientation.rawValue)"]
        all += lines(view.bounds.size)
        for line in all {
            CameraReport.log.info("\(line, privacy: .public)")
            // `devicectl --console` carries only the standard output.
            print("cameraReport: \(line)")
        }
        fflush(stdout)
    }
}
#endif

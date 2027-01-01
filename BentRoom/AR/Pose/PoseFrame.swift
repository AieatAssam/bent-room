import BentWorld

/// One camera pose from the AR session, in the device world frame: metres, y up, with the
/// camera looking down −z. The pose is for a phone held upright in portrait.
public struct PoseFrame: Sendable {
    /// Seconds on a clock that only moves forward from one frame to the next.
    public var time: Double
    /// Maps camera coordinates to device world coordinates.
    public var cameraToDevice: Mat4
    public var tracking: TrackingQuality

    public init(time: Double, cameraToDevice: Mat4, tracking: TrackingQuality) {
        self.time = time
        self.cameraToDevice = cameraToDevice
        self.tracking = tracking
    }

    /// Where the camera is on the floor plan. A plan point (x, y) is the world point (x, h, −y),
    /// as in ARCHITECTURE.md, so the plan position is (x, −z).
    public var planPosition: Vec2 {
        let position = cameraToDevice.columns[3]
        return Vec2(Double(position.x), -Double(position.z))
    }

    /// The camera's height above the floor, in metres, for a floor at `floorHeight` device metres.
    public func height(above floorHeight: Float) -> Double {
        Double(cameraToDevice.columns[3].y - floorHeight)
    }

    /// The sample that the safety monitor reads, in play-area coordinates, with the floor at `floorHeight`.
    public func sample(in frame: PlayFrame, floorHeight: Float) -> PoseSample {
        PoseSample(position: frame.toPlayArea(planPosition), height: height(above: floorHeight),
                   time: time, tracking: tracking)
    }
}

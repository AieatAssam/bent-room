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

    /// Below this horizontal length of the forward direction, the phone points less than about 15
    /// degrees from vertical, and its horizontal heading is too short to trust. Our choice.
    private static let headingFloor = 0.25

    /// The unit direction in device plan coordinates that the phone faces. When the phone points nearly
    /// straight up or down, its top edge gives the direction instead, flipped if the phone points up
    /// (then the top edge points back at the player), so the heading does not flip or become NaN.
    public var planHeading: Vec2 {
        let forward = cameraToDevice.columns[2] * -1
        let top = cameraToDevice.columns[1]
        let forwardPlan = Vec2(Double(forward.x), -Double(forward.z))
        let topPlan = Vec2(Double(top.x), -Double(top.z))
        let direction: Vec2
        if forwardPlan.length >= PoseFrame.headingFloor {
            direction = forwardPlan
        } else {
            direction = forward.y > 0 ? -topPlan : topPlan
        }
        return direction * (1 / direction.length)
    }

    /// The straight distance between two camera positions, in metres, with height included.
    public func distance(to other: PoseFrame) -> Double {
        let move = cameraToDevice.columns[3] - other.cameraToDevice.columns[3]
        return Double((move * move).sum().squareRoot())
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

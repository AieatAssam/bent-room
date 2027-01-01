import BentAR
import BentWorld

/// The play area in 3D, and the floor it stands on. Play-area 3D coordinates are plan (x, y) at
/// height h as (x, h, −y), with the south-west corner at the origin and the floor at 0.
public struct PlaySpace: Equatable, Sendable {
    public let area: PlayArea
    /// The play area's axes in device plan coordinates.
    public let frame: PlayFrame
    /// The floor's height in device world metres. Device height minus this is height above the floor.
    public let floorHeight: Float

    public init(area: PlayArea, frame: PlayFrame, floorHeight: Float) {
        self.area = area
        self.frame = frame
        self.floorHeight = floorHeight
    }

    /// The device's own plan axes, with its origin at plan (0, 0). Plan points map to 3D as (x, 0, −y).
    public static let planFrame = PlayFrame(origin: .zero, axisU: Vec2(1, 0), axisV: Vec2(0, 1))

    /// A space with the device's own axes and floor, for scripted walks that are already in play coordinates.
    public static func scripted(area: PlayArea) -> PlaySpace {
        PlaySpace(area: area, frame: planFrame, floorHeight: 0)
    }

    /// The camera pose in 3D play-area coordinates.
    public func cameraToPlay(_ pose: PoseFrame) -> Mat4 {
        PlaySpace.deviceToPlay(frame: frame, floorHeight: floorHeight) * pose.cameraToDevice
    }

    /// The camera pose in the device's plan coordinates, with the floor at height 0: the frame the walked
    /// path is drawn in, whose points are `PoseFrame.planPosition`.
    public static func cameraToPlan(_ pose: PoseFrame, floorHeight: Float) -> Mat4 {
        deviceToPlay(frame: planFrame, floorHeight: floorHeight) * pose.cameraToDevice
    }

    /// Device world to 3D play-area coordinates, for the plan frame `frame` and the floor at `floorHeight`.
    private static func deviceToPlay(frame: PlayFrame, floorHeight: Float) -> Mat4 {
        // Device world (x, y, z) is plan (x, −z) at height y. Its play-area position is the plan point
        // taken relative to the origin and projected on the two axes; height is measured from the floor.
        let u = frame.axisU
        let v = frame.axisV
        let origin = frame.origin
        return Mat4(columns: SIMD4(Float(u.x), 0, Float(-v.x), 0),
                    SIMD4(0, 1, 0, 0),
                    SIMD4(Float(-u.y), 0, Float(v.y), 0),
                    SIMD4(Float(-(origin.dot(u))), -floorHeight, Float(origin.dot(v)), 1))
    }

    /// The camera pose in scene coordinates, which are centred on `cell`: the cell's centre is the origin.
    public func cameraToScene(_ pose: PoseFrame, cell: GridCell) -> Mat4 {
        let centre = area.centre(of: cell)
        return .translation(SIMD3(Float(-centre.x), 0, Float(centre.y))) * cameraToPlay(pose)
    }

    /// The unit direction in play-area coordinates that the phone faces. When the phone points nearly
    /// straight up or down, its top edge gives the direction instead, flipped if the phone points up
    /// (then the top edge points back at the player), so the heading does not flip or become NaN.
    public func heading(_ pose: PoseFrame) -> Vec2 {
        let forward = pose.cameraToDevice.columns[2] * -1
        let top = pose.cameraToDevice.columns[1]
        let forwardPlan = Vec2(Double(forward.x), -Double(forward.z))
        let topPlan = Vec2(Double(top.x), -Double(top.z))
        let direction: Vec2
        if forwardPlan.length >= PlaySpace.headingFloor {
            direction = forwardPlan
        } else {
            direction = forward.y > 0 ? -topPlan : topPlan
        }
        let inPlay = Vec2(direction.dot(frame.axisU), direction.dot(frame.axisV))
        return inPlay * (1 / inPlay.length)
    }

    /// Below this horizontal length of the forward direction, the phone points more than about 15
    /// degrees from vertical, and its horizontal heading is too short to trust. Our choice.
    static let headingFloor = 0.25
}

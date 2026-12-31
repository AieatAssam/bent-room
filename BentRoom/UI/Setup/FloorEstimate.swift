import BentAR

/// Where the floor is, in device world height. ARKit's y = 0 is the phone's height when the
/// session started, so the floor is estimated rather than known.
public struct FloorEstimate: Sendable {
    /// The height of the phone above the floor when it is held at chest height, in metres.
    /// Used until a plane or a corner says otherwise.
    public static let assumedCameraHeight: Float = 1.4
    /// The planes that can be the floor lie this far below the camera, in metres. Tables are nearer,
    /// and reflections or the floor of a storey above or below are further.
    static let nearestFloor: Float = 0.9
    static let furthestFloor: Float = 1.9

    /// The floor from the largest plane in range, once one has been found.
    private var planeHeight: Float?
    /// The floor from the phone's height at the last corner, when no plane has been found.
    private var cornerHeight: Float?

    public init() {}

    /// The floor's height in device world metres. A plane wins over a corner, and a corner over the
    /// assumed height.
    public var height: Float {
        planeHeight ?? cornerHeight ?? -FloorEstimate.assumedCameraHeight
    }

    /// The player stood at a corner holding the phone at chest height, so the floor is that far below it.
    public mutating func markCorner(cameraHeight: Float) {
        cornerHeight = cameraHeight - FloorEstimate.assumedCameraHeight
    }

    /// Takes the floor from the largest plane lying in the floor range below the camera. Planes
    /// outside that range are ignored, and with none in range the estimate stays as it was.
    public mutating func update(planes: [HorizontalPlane], cameraHeight: Float) {
        let inRange = planes.filter { plane in
            let below = cameraHeight - plane.height
            return below >= FloorEstimate.nearestFloor && below <= FloorEstimate.furthestFloor
        }
        guard let largest = inRange.max(by: { $0.area < $1.area }) else { return }
        planeHeight = largest.height
    }
}

import BentAR

/// Where the floor is, in device world height. ARKit's y = 0 is the phone's height when the
/// session started, so the floor is estimated rather than known.
public struct FloorEstimate: Sendable {
    /// The height of the phone above the floor when it is held at chest height, in metres.
    /// Used until a plane or a corner says otherwise.
    public static let assumedCameraHeight: Float = 1.4
    /// The planes that can be the floor lie this far below the camera, in metres. A phone held low, by a
    /// child or from a wheelchair, can be 0.5 m above the floor. Reflections and the floor of a storey above
    /// or below are further than `furthestFloor`. A table can be nearer than the floor, so the lowest plane
    /// in range is taken.
    static let nearestFloor: Float = 0.5
    static let furthestFloor: Float = 1.9
    /// A plane smaller than this is a patch of something other than the floor. Our choice.
    static let minimumFloorArea: Float = 0.5

    /// The floor from the lowest plane in range, once one has been found.
    private var planeHeight: Float?
    /// The floor from the phone's height at the last corner, when no plane has been found.
    private var cornerHeight: Float?

    public init() {}

    /// The floor's height in device world metres. A plane wins over a corner, and a corner over the
    /// assumed height.
    public var height: Float {
        planeHeight ?? cornerHeight ?? -FloorEstimate.assumedCameraHeight
    }

    /// Whether ARKit has shown a plane that can be the floor. The grid is not confirmed until it has.
    public var hasPlane: Bool { planeHeight != nil }

    /// The player stood at a corner holding the phone at chest height, so the floor is that far below it.
    public mutating func markCorner(cameraHeight: Float) {
        cornerHeight = cameraHeight - FloorEstimate.assumedCameraHeight
    }

    /// Takes the floor from the lowest plane of useful size lying in the floor range below the camera.
    /// Planes outside that range, or too small, are ignored, and with none left the estimate stays as it was.
    public mutating func update(planes: [HorizontalPlane], cameraHeight: Float) {
        let floors = planes.filter { plane in
            let below = cameraHeight - plane.height
            return below >= FloorEstimate.nearestFloor && below <= FloorEstimate.furthestFloor
                && plane.area >= FloorEstimate.minimumFloorArea
        }
        guard let lowest = floors.min(by: { $0.height < $1.height }) else { return }
        planeHeight = lowest.height
    }
}

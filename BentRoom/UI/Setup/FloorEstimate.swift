import BentAR

/// Where the floor is, in device world height: the real ground, indoors or out. ARKit's y = 0 is the
/// phone's height when the session started, so the floor is estimated rather than known. The estimate only
/// sets the height things are drawn at, never where they are on the plan, so nothing waits for a plane.
public struct FloorEstimate: Sendable {
    /// The height above the floor of a phone or tablet held in front of the chest, in metres.
    /// Used until a plane says otherwise. Our choice.
    public static let assumedCameraHeight: Float = 1.3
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
    /// The floor as guessed from the height of the phone, used until a plane has been found.
    private var guessedHeight = -FloorEstimate.assumedCameraHeight

    public init() {}

    /// The floor's height in device world metres. A plane wins over the guess.
    public var height: Float { planeHeight ?? guessedHeight }

    /// Guesses the floor at the assumed height below the phone. Called for each pose while the square follows
    /// the player, and not once it is placed, so a placed square does not bob with the phone.
    public mutating func follow(cameraHeight: Float) {
        guessedHeight = cameraHeight - FloorEstimate.assumedCameraHeight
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

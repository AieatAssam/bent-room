#if canImport(CoreVideo) && canImport(CoreGraphics)
import BentAR
import BentRender
import BentWorld
import CoreGraphics
import CoreVideo

/// Everything the full-screen Metal view shows in one frame. Screens fill it in and the stage
/// draws it, back to front: the backdrop, the floor grid, the virtual rooms, the held item.
public struct StageContent {
    public enum Backdrop {
        /// The live camera image, with ARKit's display transform (normalised image coordinates
        /// to normalised view coordinates, for portrait).
        case camera(CVPixelBuffer, displayTransform: CGAffineTransform)
        /// A plain neutral colour, for the simulator, which has no camera.
        case plain
    }

    /// The play area on the real ground, tinted, with its outline and cell lines, drawn until the level starts.
    public struct FloorGrid {
        public var area: PlayArea
        /// Seen in play-area coordinates: the south-west corner is the origin and the floor is y = 0.
        public var camera: Camera

        public init(area: PlayArea, camera: Camera) {
            self.area = area
            self.camera = camera
        }
    }

    public var backdrop: Backdrop
    /// Mirror Hands: flips the camera image left to right. Nothing else is flipped.
    public var backdropMirrored = false
    public var floorGrid: FloorGrid?
    /// The virtual rooms, or nil when only the real room is shown.
    public var scene: FrameScene?
    /// 0 shows only the backdrop, 1 shows only the virtual rooms.
    public var sceneOpacity: Double = 1
    /// The item in the player's hand, drawn small in the bottom left corner. It is never
    /// mirrored, whatever room the player is in.
    public var heldItem: MeshKey?

    public init(backdrop: Backdrop) {
        self.backdrop = backdrop
    }
}
#endif

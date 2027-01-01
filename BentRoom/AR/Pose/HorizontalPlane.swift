/// A flat, horizontal surface that ARKit has found, in device world metres: y is up, and y = 0
/// is the phone's height when the session started. Used to estimate where the floor is.
public struct HorizontalPlane: Hashable, Sendable {
    /// The height of the surface, at the centre of the plane.
    public var height: Float
    /// The plane's extent in square metres. Tables and floors both show up; the largest is the floor.
    public var area: Float

    public init(height: Float, area: Float) {
        self.height = height
        self.area = area
    }
}

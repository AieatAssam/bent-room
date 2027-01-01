/// The heights of the things lying on a room's floor, in metres above the floor. Each layer sits
/// on the one below it, so no two top faces share a height and none z-fight.
public enum FloorLayers {
    /// Top of the inlaid border round the floor, 1 mm: a card strip laid on the floor.
    public static let borderTop: Float = 0.001
    /// Top of the floor sign, 2 mm: a marking on the floor.
    public static let signTop: Float = 0.002
    /// Top of the chalk tally, 4 mm: chalk stands above the floor sign it is drawn on.
    public static let chalkTop: Float = 0.004
    /// Top of the thread, 6 mm: the thread lies over the chalk and the sign.
    public static let threadTop: Float = 0.006
    /// Top of the guide's path, 8 mm: it says where to go now, so nothing covers it.
    public static let guideTop: Float = 0.008
}

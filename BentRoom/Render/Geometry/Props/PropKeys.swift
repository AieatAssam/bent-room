/// Mesh keys for the things levels put in rooms. `StandardMeshes` builds them.
///
/// Every prop mesh is built in its own coordinates with the origin on the floor at the
/// prop's centre, facing plan east (+x), and is placed with a `Prop.transform`.
public enum PropKeys {
    /// Level 1: the lantern the player puts down.
    public static let lantern = MeshKey("prop/lantern")
    /// The player's own figure, holding a phone in its right hand, about 1.7 m tall.
    public static let figure = MeshKey("prop/figure")
    /// Level 2: the key, drawn as the player holds it (not mirrored).
    public static let key = MeshKey("prop/key")
    /// Level 2: the lock plate on its stand. The key above fits it only when one of the
    /// two is mirrored.
    public static let lock = MeshKey("prop/lock")
    /// Level 3: the beacon to find.
    public static let beacon = MeshKey("prop/beacon")
    /// Level 3: a strip of thread one metre long, lying on the floor from the origin to
    /// (1, 0). Scaled and turned by its transform to join two points.
    public static let thread = MeshKey("prop/thread")
    /// Level 2: the stand the key rests on, from the floor up to the key's height.
    public static let keyStand = MeshKey("prop/key-stand")
    /// Level 3: the chalk ring round the foot of the pillar the walk begins beside, on the floor.
    public static let pillarRing = MeshKey("prop/pillar-ring")

    /// The guide's path on the floor, through the doorway to take next.
    public static let guidePath = MeshKey("prop/guide-path")
    /// The guide's marker, hung over the object to reach next. Its origin is at its tip, not on the floor.
    public static let guideMarker = MeshKey("prop/guide-marker")

    /// Level 3: chalk tally marks on the floor, `count` strokes (1 to 5; the fifth
    /// stroke crosses the other four).
    public static func chalk(_ count: Int) -> MeshKey {
        precondition((1...maximumChalkCount).contains(count), "chalk marks count from 1 to 5")
        return MeshKey("prop/chalk/\(count)")
    }

    /// Five rooms meet at a pillar, so the tally never needs more than five strokes.
    public static let maximumChalkCount = 5
}

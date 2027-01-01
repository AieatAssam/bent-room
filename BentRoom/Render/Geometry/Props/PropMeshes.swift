import BentWorld

/// The mesh for each prop key in `PropKeys`, or nil for any other key.
public enum PropMeshes {
    public static func mesh(for key: MeshKey) -> Mesh? {
        switch key {
        case PropKeys.lantern: return LanternMesh.mesh()
        case PropKeys.figure: return FigureMesh.mesh()
        case PropKeys.key: return KeyMesh.mesh()
        case PropKeys.lock: return LockMesh.mesh()
        case PropKeys.beacon: return BeaconMesh.mesh()
        case PropKeys.thread: return ThreadMesh.mesh()
        case PropKeys.keyStand: return KeyStandMesh.mesh()
        case PropKeys.pillarRing: return PillarRingMesh.mesh()
        case PropKeys.guidePath: return GuidePathMesh.mesh()
        case PropKeys.guideMarker: return GuideMarkerMesh.mesh()
        default: break
        }
        for count in 1...PropKeys.maximumChalkCount where key == PropKeys.chalk(count) {
            return ChalkMesh.mesh(count: count)
        }
        return nil
    }
}

// swift-tools-version: 6.0
import PackageDescription

// The app's logic lives in these library targets so that everything which does
// not need a phone can be built and tested with `swift test` on macOS and Linux.
// The Xcode project (BentRoom.xcodeproj) wraps them in the iOS app.
let package = Package(
    name: "BentRoom",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "BentRoomKit", targets: ["BentWorld"]),
    ],
    targets: [
        .target(name: "BentWorld", path: "BentRoom/World"),
        .testTarget(name: "WorldTests", dependencies: ["BentWorld"], path: "BentRoomTests/WorldTests"),
    ]
)

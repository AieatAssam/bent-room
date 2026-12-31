// swift-tools-version: 6.0
import PackageDescription

// The app's logic lives in these library targets so that everything which does
// not need a phone can be built and tested with `swift test` on macOS and Linux.
// The Xcode project (BentRoom.xcodeproj) wraps them in the iOS app.
let package = Package(
    name: "BentRoom",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "BentRoomKit", targets: ["BentWorld", "BentRender", "BentAR", "BentLevels", "BentAudio", "BentUI"]),
    ],
    targets: [
        .target(name: "BentWorld", path: "BentRoom/World"),
        .target(name: "BentRender", dependencies: ["BentWorld"], path: "BentRoom/Render"),
        .target(name: "BentAR", dependencies: ["BentWorld"], path: "BentRoom/AR"),
        .target(name: "BentLevels", dependencies: ["BentWorld", "BentAR"], path: "BentRoom/Levels"),
        .target(name: "BentAudio", dependencies: ["BentWorld"], path: "BentRoom/Audio"),
        .target(name: "BentUI", dependencies: ["BentWorld", "BentRender", "BentAR", "BentLevels", "BentAudio"], path: "BentRoom/UI"),
        .testTarget(name: "WorldTests", dependencies: ["BentWorld"], path: "BentRoomTests/WorldTests"),
        .testTarget(name: "RenderTests", dependencies: ["BentRender"], path: "BentRoomTests/RenderTests"),
        .testTarget(name: "ARTests", dependencies: ["BentAR"], path: "BentRoomTests/ARTests"),
        .testTarget(name: "LevelsTests", dependencies: ["BentLevels"], path: "BentRoomTests/LevelsTests"),
    ]
)

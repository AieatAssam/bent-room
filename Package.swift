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
        .target(name: "BentLevels", dependencies: ["BentWorld", "BentRender", "BentAR"], path: "BentRoom/Levels"),
        .target(name: "BentAudio", dependencies: ["BentLevels"], path: "BentRoom/Audio"),
        .target(name: "BentUI", dependencies: ["BentWorld", "BentRender", "BentAR", "BentLevels", "BentAudio"], path: "BentRoom/UI"),
        .testTarget(name: "LevelsTests", dependencies: ["BentLevels"], path: "BentRoomTests/LevelsTests"),
        .executableTarget(name: "bentframes", dependencies: ["BentWorld", "BentRender", "BentAR", "BentLevels"], path: "Tools/bentframes"),
        .testTarget(name: "RenderTests", dependencies: ["BentRender"], path: "BentRoomTests/RenderTests"),
        .testTarget(name: "ARTests", dependencies: ["BentAR"], path: "BentRoomTests/ARTests"),
        .testTarget(name: "AudioTests", dependencies: ["BentAudio"], path: "BentRoomTests/AudioTests"),
        .testTarget(name: "UITests", dependencies: ["BentUI"], path: "BentRoomTests/UITests"),
        .testTarget(name: "WorldTests", dependencies: ["BentWorld"], path: "BentRoomTests/WorldTests"),
    ]
)

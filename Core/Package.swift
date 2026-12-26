// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "TrainingCore",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [
        .library(name: "TrainingCore", targets: ["TrainingCore"]),
        .library(name: "ScreenshotReader", targets: ["ScreenshotReader"]),
    ],
    targets: [
        .target(name: "TrainingCore"),
        // Uses Apple's Vision. On Linux this target and its tests are empty.
        .target(name: "ScreenshotReader", dependencies: ["TrainingCore"]),
        .testTarget(name: "TrainingCoreTests", dependencies: ["TrainingCore"]),
        .testTarget(name: "ScreenshotReaderTests", dependencies: ["ScreenshotReader"]),
    ]
)

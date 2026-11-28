// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "EyeRest",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "EyeRest", targets: ["EyeRest"])],
    targets: [
        .target(name: "EyeCore"),
        .executableTarget(name: "EyeRest", dependencies: ["EyeCore"]),
        .testTarget(name: "EyeCoreTests", dependencies: ["EyeCore"])
    ]
)

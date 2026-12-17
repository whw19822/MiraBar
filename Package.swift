// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "MiraBar",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "MirrorCore"),
        .executableTarget(name: "MiraBar", dependencies: ["MirrorCore"]),
        .testTarget(name: "MirrorCoreTests", dependencies: ["MirrorCore"])
    ]
)

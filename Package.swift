// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MouseControl",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "HandControl"),
        .executableTarget(name: "MouseControl", dependencies: ["HandControl"]),
        .testTarget(name: "HandControlTests", dependencies: ["HandControl"]),
    ]
)

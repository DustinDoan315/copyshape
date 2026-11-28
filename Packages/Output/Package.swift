// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Output",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "Output", targets: ["Output"]),
    ],
    targets: [
        .target(name: "Output"),
        .testTarget(name: "OutputTests", dependencies: ["Output"]),
    ]
)

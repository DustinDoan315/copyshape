// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "FormatEngine",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "FormatEngine", targets: ["FormatEngine"]),
    ],
    dependencies: [
        .package(path: "../Recognize"),
    ],
    targets: [
        .target(name: "FormatEngine", dependencies: ["Recognize"]),
        .testTarget(name: "FormatEngineTests", dependencies: ["FormatEngine", "Recognize"]),
    ]
)

// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Recognize",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "Recognize", targets: ["Recognize"]),
    ],
    targets: [
        .target(name: "Recognize"),
        .testTarget(name: "RecognizeTests", dependencies: ["Recognize"]),
    ]
)

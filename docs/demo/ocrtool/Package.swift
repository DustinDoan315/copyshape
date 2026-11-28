// swift-tools-version: 6.0
// Runs the real Recognize + FormatEngine pipeline on demo frames (used by ../render.sh).
import PackageDescription

let package = Package(
    name: "ocrtool",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(path: "../../../Packages/Recognize"),
        .package(path: "../../../Packages/FormatEngine"),
    ],
    targets: [.executableTarget(name: "ocrtool", dependencies: ["Recognize", "FormatEngine"])]
)

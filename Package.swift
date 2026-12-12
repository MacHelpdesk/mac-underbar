// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Underbar",
    defaultLocalization: "zh-Hant",
    platforms: [.macOS("27.0")],
    targets: [
        .executableTarget(name: "Underbar"),
        .testTarget(name: "UnderbarTests", dependencies: ["Underbar"]),
    ]
)

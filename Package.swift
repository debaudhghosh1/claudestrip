// swift-tools-version:5.5
import PackageDescription

let package = Package(
    name: "ClaudeStrip",
    platforms: [
        .macOS(.v12)
    ],
    targets: [
        .executableTarget(
            name: "ClaudeStrip",
            path: "Sources/ClaudeStrip"
        )
    ]
)

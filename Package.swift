// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "Happybar",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "Happybar",
            path: "Sources/Happybar"
        )
    ]
)

// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "Happybar",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "HappybarCore", targets: ["HappybarCore"])
    ],
    targets: [
        .target(
            name: "HappybarCore",
            path: "Sources/HappybarCore"
        ),
        .executableTarget(
            name: "Happybar",
            dependencies: ["HappybarCore"],
            path: "Sources/Happybar"
),
        .executableTarget(name: "HappybarActivity"),
        .testTarget(
            name: "HappybarCoreTests",
            dependencies: ["HappybarCore"],
            path: "Tests/HappybarCoreTests"
        ),
        .testTarget(
            name: "HappybarTests",
            dependencies: ["Happybar"]
        )
    ]
)
// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Milix",
    defaultLocalization: "en",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "Milix", targets: ["Milix"])
    ],
    dependencies: [],
    targets: [
        .target(
            name: "MilixCore",
            path: "Sources/MilixCore",
            resources: [.copy("Resources/schemes")]
        ),
        .executableTarget(
            name: "Milix",
            dependencies: ["MilixCore"],
            path: "Sources/MilixApp",
            resources: [
                .copy("Resources/Icons")
            ]
        ),
        .testTarget(
            name: "MilixTests",
            dependencies: ["MilixCore"],
            path: "Tests/MilixTests"
        )
    ]
)

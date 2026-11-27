// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Milix",
    defaultLocalization: "en",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "Milix", targets: ["Milix"])
    ],
    dependencies: [
        .package(url: "https://github.com/migueldeicaza/SwiftTerm.git", exact: "1.19.0")
    ],
    targets: [
        .target(
            name: "MilixCore",
            path: "Sources/MilixCore",
            resources: [.copy("Resources/schemes")]
        ),
        .executableTarget(
            name: "Milix",
            dependencies: ["MilixCore", "SwiftTerm"],
            path: "Sources/MilixApp",
            resources: [
                .copy("Resources/Icons"),
                .process("Resources/Localization")
            ],
            linkerSettings: [.linkedLibrary("iconv")]
        ),
        .testTarget(
            name: "MilixTests",
            dependencies: ["MilixCore", "Milix"],
            path: "Tests/MilixTests"
        )
    ]
)

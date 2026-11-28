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
        .package(path: "Vendor/SwiftTerm")
    ],
    targets: [
        .target(
            name: "MilixCore",
            dependencies: [.product(name: "TerminalPatterns", package: "SwiftTerm")],
            path: "Sources/MilixCore",
            resources: [.copy("Resources/schemes"), .copy("Resources/x11-colors")]
        ),
        .target(name: "MilixUpdater", linkerSettings: [.linkedFramework("AppKit")]),
        .executableTarget(
            name: "Milix",
            dependencies: ["MilixCore", "SwiftTerm", "MilixUpdater"],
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

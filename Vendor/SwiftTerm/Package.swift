// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "SwiftTerm",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "SwiftTerm", targets: ["SwiftTerm"]),
        .library(name: "TerminalPatterns", targets: ["TerminalPatterns"])
    ],
    targets: [
        .target(name: "CPcre2", exclude: ["LICENSE"], cSettings: [
            .define("HAVE_CONFIG_H"), .define("PCRE2_CODE_UNIT_WIDTH", to: "8")
        ]),
        .target(name: "TerminalPatterns", dependencies: ["CPcre2"]),
        .target(name: "SwiftTerm", dependencies: ["TerminalPatterns"], resources: [.process("Apple/Metal/Shaders.metal")])
    ]
)

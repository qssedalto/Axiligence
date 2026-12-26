// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Axiligence",
    defaultLocalization: "en",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "axiligence", targets: ["axiligence"]),
        .executable(name: "seldon", targets: ["seldon"])
    ],
    dependencies: [
        .package(url: "https://github.com/jpsim/Yams", from: "6.0.1")
    ],
    targets: [
        .executableTarget(name: "axiligence", dependencies: ["AxiligenceCore"], path: "Sources/Launch"),
        .executableTarget(name: "seldon", dependencies: ["AxiligenceCore"], path: "Sources/Legacy"),
        .target(
            name: "AxiligenceCore",
            dependencies: ["Yams"],
            path: "Sources/seldon",
            resources: [.process("Localization"), .copy("Renderer"), .copy("Resources/Help"), .copy("Resources/TitleGeneration")]
        ),
        .testTarget(name: "AxiligenceTests", dependencies: ["AxiligenceCore"])
    ]
)

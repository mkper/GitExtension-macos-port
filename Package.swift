// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "GitClient",
    defaultLocalization: "ru",
    platforms: [.macOS(.v26)],
    products: [
        .executable(name: "GitClient", targets: ["GitClient"]),
        .executable(name: "GitEditor", targets: ["GitEditor"])
    ],
    targets: [
        .target(name: "GitCore"),
        .executableTarget(name: "GitClient", dependencies: ["GitCore"], resources: [.process("Resources")]),
        .executableTarget(name: "GitEditor"),
        .testTarget(name: "GitCoreUnitTests", dependencies: ["GitCore"]),
        .testTarget(name: "GitCoreTests", dependencies: ["GitCore"])
    ],
    swiftLanguageModes: [.v6]
)

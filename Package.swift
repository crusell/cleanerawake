// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "CleanerAwake",
    platforms: [.macOS(.v26)],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.10.1"),
    ],
    targets: [
        .target(name: "AwakeCore"),
        .executableTarget(
            name: "CleanerAwake",
            dependencies: ["AwakeCore", .product(name: "Sparkle", package: "Sparkle")],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        .testTarget(name: "AwakeCoreTests", dependencies: ["AwakeCore"]),
        .testTarget(name: "CleanerAwakeTests", dependencies: ["CleanerAwake"]),
    ]
)

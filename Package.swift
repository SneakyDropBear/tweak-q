// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TweakQ",
    platforms: [.macOS("14.4")],
    targets: [
        .target(name: "CEQ", linkerSettings: [.linkedFramework("CoreAudio")]),
        .executableTarget(name: "TweakQ", dependencies: ["CEQ"]),
        .testTarget(name: "CEQTests", dependencies: ["CEQ"]),
    ],
    swiftLanguageModes: [.v5]
)

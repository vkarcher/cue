// swift-tools-version: 6.2
import PackageDescription

// What a GeForce NOW session needs, for Cue itself and for the owner's other apps.
let package = Package(
    name: "Cue",
    defaultLocalization: "en",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "GameSession", targets: ["GameSession"]),
        .library(name: "GameNetworkService", targets: ["GameNetworkService"]),
    ],
    targets: [
        // Apart from the rest, so the root daemon carries no television code.
        .target(name: "GameNetworkService", path: "GameNetworkService"),
        .target(name: "GameSession", dependencies: ["GameNetworkService"], path: "GameSession", resources: [.process("Resources")]),
    ]
)

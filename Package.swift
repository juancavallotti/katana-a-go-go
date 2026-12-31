// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "KatanaKit",
    //everything in this package builds for both, the apps are only thin shells on top.
    //the iPhone app is only for Juan's phone, so there we can count on Liquid Glass being around.
    platforms: [.macOS(.v14), .iOS("26.0")],
    products: [
        .library(name: "KatanaCore", targets: ["KatanaCore"]),
        .library(name: "KatanaMIDI", targets: ["KatanaMIDI"]),
        .library(name: "KatanaUI", targets: ["KatanaUI"]),
        .library(name: "KatanaAgent", targets: ["KatanaAgent"]),
    ],
    dependencies: [
        .package(url: "https://github.com/pointfreeco/swift-composable-architecture", from: "1.27.1"),
    ],
    targets: [
        .target(name: "KatanaCore"),
        .target(name: "KatanaMIDI", dependencies: ["KatanaCore"]),
        .target(name: "KatanaAudio", dependencies: ["KatanaCore"]),
        .target(name: "KatanaAgent", dependencies: ["KatanaCore"]),
        .target(
            name: "KatanaUI",
            dependencies: [
                "KatanaAgent",
                "KatanaCore",
                "KatanaMIDI",
                "KatanaAudio",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
            ],
            resources: [.process("Resources")]
        ),
        //a read-only command line check, to see what a real amp answers.
        .executableTarget(name: "katana-probe", dependencies: ["KatanaCore", "KatanaMIDI"]),
        //what the AI agents start, the Mac app brings its own copy inside.
        .executableTarget(name: "katana-mcp", dependencies: ["KatanaAgent"]),
        .testTarget(name: "KatanaCoreTests", dependencies: ["KatanaCore"]),
        .testTarget(name: "KatanaMIDITests", dependencies: ["KatanaMIDI"]),
        .testTarget(name: "KatanaAudioTests", dependencies: ["KatanaAudio"]),
        .testTarget(name: "KatanaAgentTests", dependencies: ["KatanaAgent"]),
        .testTarget(name: "KatanaUITests", dependencies: ["KatanaUI"]),
    ]
)

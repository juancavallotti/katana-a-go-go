// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "KatanaKit",
    //everything in this package builds for both, the apps are only thin shells on top.
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        .library(name: "KatanaCore", targets: ["KatanaCore"]),
        .library(name: "KatanaMIDI", targets: ["KatanaMIDI"]),
        .library(name: "KatanaUI", targets: ["KatanaUI"]),
    ],
    dependencies: [
        .package(url: "https://github.com/pointfreeco/swift-composable-architecture", from: "1.27.1"),
    ],
    targets: [
        .target(name: "KatanaCore"),
        .target(name: "KatanaMIDI", dependencies: ["KatanaCore"]),
        .target(name: "KatanaAudio", dependencies: ["KatanaCore"]),
        .target(
            name: "KatanaUI",
            dependencies: [
                "KatanaCore",
                "KatanaMIDI",
                "KatanaAudio",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
            ],
            resources: [.process("Resources")]
        ),
        //a read-only command line check, to see what a real amp answers.
        .executableTarget(name: "katana-probe", dependencies: ["KatanaCore", "KatanaMIDI"]),
        .testTarget(name: "KatanaCoreTests", dependencies: ["KatanaCore"]),
        .testTarget(name: "KatanaMIDITests", dependencies: ["KatanaMIDI"]),
        .testTarget(name: "KatanaAudioTests", dependencies: ["KatanaAudio"]),
        .testTarget(name: "KatanaUITests", dependencies: ["KatanaUI"]),
    ]
)

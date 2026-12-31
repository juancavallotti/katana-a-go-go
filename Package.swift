// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "KatanaKit",
    //everything in this package builds for both, the apps are only thin shells on top.
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        .library(name: "KatanaCore", targets: ["KatanaCore"]),
        .library(name: "KatanaMIDI", targets: ["KatanaMIDI"]),
    ],
    targets: [
        .target(name: "KatanaCore"),
        .target(name: "KatanaMIDI", dependencies: ["KatanaCore"]),
        //a read-only command line check, to see what a real amp answers.
        .executableTarget(name: "katana-probe", dependencies: ["KatanaCore", "KatanaMIDI"]),
        .testTarget(name: "KatanaCoreTests", dependencies: ["KatanaCore"]),
        .testTarget(name: "KatanaMIDITests", dependencies: ["KatanaMIDI"]),
    ]
)

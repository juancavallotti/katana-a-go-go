// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "KatanaKit",
    //everything in this package builds for both, the apps are only thin shells on top.
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        .library(name: "KatanaCore", targets: ["KatanaCore"]),
    ],
    targets: [
        .target(name: "KatanaCore"),
        .testTarget(name: "KatanaCoreTests", dependencies: ["KatanaCore"]),
    ]
)

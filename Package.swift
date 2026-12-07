// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "StroopTest",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "StroopTest", targets: ["StroopTest"]),
        .library(name: "StroopCore", targets: ["StroopCore"]),
    ],
    targets: [
        // Pure logic: trial generation, session state machine, scoring, CSV.
        .target(name: "StroopCore"),
        // SwiftUI app (one window).
        .executableTarget(name: "StroopTest", dependencies: ["StroopCore"]),
        .testTarget(name: "StroopCoreTests", dependencies: ["StroopCore"]),
    ]
)

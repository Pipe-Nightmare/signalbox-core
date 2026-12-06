// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SignalboxCore",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "SignalboxCore", targets: ["SignalboxCore"]),
        .executable(name: "signalbox-fixture", targets: ["SignalboxFixture"])
    ],
    targets: [
        .target(name: "SignalboxCore"),
        .executableTarget(name: "SignalboxFixture", dependencies: ["SignalboxCore"]),
        .testTarget(name: "SignalboxCoreTests", dependencies: ["SignalboxCore"], resources: [.copy("Fixtures")])
    ]
)

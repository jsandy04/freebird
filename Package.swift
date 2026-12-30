// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Freebird",
    platforms: [.macOS(.v26)],
    targets: [
        .target(name: "FreebirdCore"),
        .executableTarget(name: "Freebird", dependencies: ["FreebirdCore"]),
        .executableTarget(name: "bird", dependencies: ["FreebirdCore"]),
    ],
    swiftLanguageModes: [.v5]
)

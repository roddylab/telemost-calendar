// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TelemostKit",
    defaultLocalization: "en",
    platforms: [.macOS(.v13), .iOS(.v16)],
    products: [
        .library(name: "TelemostKit", targets: ["TelemostKit"]),
    ],
    targets: [
        .target(
            name: "TelemostKit",
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "TelemostKitTests",
            dependencies: ["TelemostKit"],
            resources: [.copy("Fixtures")]
        ),
    ]
)

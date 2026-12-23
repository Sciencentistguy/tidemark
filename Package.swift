// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Tidemark",
    platforms: [.macOS(.v15)],
    products: [.executable(name: "Tidemark", targets: ["Tidemark"])],
    targets: [
        .target(
            name: "CSensors",
            linkerSettings: [.linkedFramework("IOKit"), .linkedFramework("CoreFoundation")]
        ),
        .target(name: "TidemarkCore", dependencies: ["CSensors"]),
        .executableTarget(name: "Tidemark", dependencies: ["TidemarkCore"]),
        .testTarget(name: "TidemarkCoreTests", dependencies: ["TidemarkCore"]),
    ],
    swiftLanguageModes: [.v6]
)

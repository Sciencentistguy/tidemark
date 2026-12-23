// swift-tools-version: 6.2
import PackageDescription

#if arch(arm64)
let rustTarget = "aarch64-apple-darwin"
#else
let rustTarget = "x86_64-apple-darwin"
#endif

let package = Package(
    name: "Tidemark",
    platforms: [.macOS(.v15)],
    products: [.executable(name: "Tidemark", targets: ["Tidemark"])],
    targets: [
        // A Rust library, which Cargo must build first: scripts/swiftpm.sh does so.
        .systemLibrary(name: "CSensors"),
        .target(
            name: "TidemarkCore",
            dependencies: ["CSensors"],
            linkerSettings: [.unsafeFlags(["-L\(Context.packageDirectory)/.build/cargo/\(rustTarget)/release"])]
        ),
        .executableTarget(name: "Tidemark", dependencies: ["TidemarkCore"]),
        .testTarget(name: "TidemarkCoreTests", dependencies: ["TidemarkCore"]),
    ],
    swiftLanguageModes: [.v6]
)

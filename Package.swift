// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "NotchPlayer",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "NotchPlayer", targets: ["NotchPlayer"]),
        .executable(name: "NotchPlayerChecks", targets: ["NotchPlayerChecks"]),
    ],
    targets: [
        // The app's code. It is built for testing in debug only, which is what
        // lets the checks read it; nothing testing-related ships in release.
        .target(
            name: "NotchPlayerCore",
            path: "Sources/NotchPlayerCore",
            swiftSettings: [.unsafeFlags(["-enable-testing"], .when(configuration: .debug))]
        ),
        .executableTarget(
            name: "NotchPlayer",
            dependencies: ["NotchPlayerCore"],
            path: "Sources/NotchPlayer"
        ),
        // The checks are their own binary, and they exist only in debug: a
        // release build of this target is a stub, so the app never ships them.
        // `scripts/build-app.sh` builds the debug one beside the app.
        .executableTarget(
            name: "NotchPlayerChecks",
            dependencies: ["NotchPlayerCore"],
            path: "Sources/NotchPlayerChecks"
        ),
    ]
)

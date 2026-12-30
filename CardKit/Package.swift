// swift-tools-version:5.9
import PackageDescription

// Everything the app does to pixels, with no Apple framework in it, so it builds and is checked on Linux too.
let package = Package(
    name: "CardKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "CardKit", targets: ["CardKit"])],
    targets: [
        // Always optimised: a debug build of the pixel loops takes minutes a card.
        .target(name: "CardKit", swiftSettings: [.unsafeFlags(["-O"])]),
        .executableTarget(name: "cardtool", dependencies: ["CardKit"]),
    ]
)

// swift-tools-version: 6.2
import PackageDescription

// Paint by Moonlight's own core, as its repository has it: ci/moonlight.sh fetches Sources/.
let package = Package(
    name: "PaintCore",
    platforms: [.iOS("26.0")],
    products: [.library(name: "PaintCore", targets: ["PaintCore"])],
    targets: [
        .target(name: "PaintCore", swiftSettings: [
            .unsafeFlags(["-O"], .when(configuration: .debug)),
            .unsafeFlags(["-Ounchecked", "-wmo"], .when(configuration: .release)),
        ]),
    ],
    swiftLanguageModes: [.v6]
)

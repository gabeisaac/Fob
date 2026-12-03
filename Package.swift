// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Fob",
    platforms: [
        .macOS(.v13),
        .iOS(.v17)
    ],
    products: [
        .library(name: "FobCore", targets: ["FobCore"])
    ],
    targets: [
        .target(
            name: "FobCore",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "FobCoreTests",
            dependencies: ["FobCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        )
    ]
)

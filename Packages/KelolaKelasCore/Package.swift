// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "KelolaKelasCore",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
    ],
    products: [
        .library(
            name: "KelolaKelasCore",
            targets: ["KelolaKelasCore"]
        ),
    ],
    targets: [
        .target(
            name: "KelolaKelasCore"
        ),
        .testTarget(
            name: "KelolaKelasCoreTests",
            dependencies: ["KelolaKelasCore"]
        ),
    ]
)

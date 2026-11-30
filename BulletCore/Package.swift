// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "BulletCore",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "BulletCore", targets: ["BulletCore"]),
    ],
    targets: [
        .target(name: "BulletCore"),
        .testTarget(name: "BulletCoreTests", dependencies: ["BulletCore"]),
    ]
)

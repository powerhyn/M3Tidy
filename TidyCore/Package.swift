// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TidyCore",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        .library(name: "TidyCore", targets: ["TidyCore"]),
    ],
    targets: [
        .target(name: "TidyCore"),
        .testTarget(name: "TidyCoreTests", dependencies: ["TidyCore"]),
    ]
)

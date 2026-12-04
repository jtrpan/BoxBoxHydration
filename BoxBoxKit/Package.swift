// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "BoxBoxKit",
    platforms: [.iOS(.v26), .watchOS(.v26), .macOS(.v26)],
    products: [.library(name: "BoxBoxKit", targets: ["BoxBoxKit"])],
    targets: [
        .target(name: "BoxBoxKit"),
        .testTarget(name: "BoxBoxKitTests", dependencies: ["BoxBoxKit"]),
    ]
)

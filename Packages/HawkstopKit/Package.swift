// swift-tools-version: 6.0
import PackageDescription
let package = Package(
    name: "HawkstopKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "HawkstopKit", targets: ["HawkstopKit"])],
    targets: [.target(name: "HawkstopKit", resources: [.process("Resources")]), .testTarget(name: "HawkstopKitTests", dependencies: ["HawkstopKit"])]
)

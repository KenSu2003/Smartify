// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SmartifyCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "SmartifyCore", targets: ["SmartifyCore"])],
    targets: [.target(name: "SmartifyCore"), .testTarget(name: "SmartifyCoreTests", dependencies: ["SmartifyCore"], resources: [.copy("Fixtures")])]
)

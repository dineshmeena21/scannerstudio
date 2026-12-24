// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ScannerCore",
    platforms: [.macOS(.v13), .iOS(.v17)],
    products: [.library(name: "ScannerCore", targets: ["ScannerCore"])],
    targets: [
        .target(name: "ScannerCore", path: "ScannerStudio/Core"),
        .testTarget(name: "ScannerCoreTests", dependencies: ["ScannerCore"])
    ]
)

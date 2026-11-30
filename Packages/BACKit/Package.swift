// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "BACKit",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [.library(name: "BACKit", targets: ["BACKit"])],
    targets: [
        .target(name: "BACKit"),
        .testTarget(name: "BACKitTests", dependencies: ["BACKit"]),
    ]
)

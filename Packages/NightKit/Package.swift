// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "NightKit",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [.library(name: "NightKit", targets: ["NightKit"])],
    dependencies: [.package(path: "../BACKit")],
    targets: [
        .target(name: "NightKit", dependencies: [.product(name: "BACKit", package: "BACKit")]),
        .testTarget(name: "NightKitTests", dependencies: ["NightKit", .product(name: "BACKit", package: "BACKit")]),
    ]
)

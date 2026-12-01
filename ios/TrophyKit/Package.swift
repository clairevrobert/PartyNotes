// swift-tools-version:5.9
import PackageDescription

// Stretch 1b trophy logic with no UI, Firebase or network (docs/CONTRACTS.md section 3,
// "Stretch 1b"). Writes come back as NightKit.FirestoreWrite lists, like NightSync does.
let package = Package(
    name: "TrophyKit",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [.library(name: "TrophyKit", targets: ["TrophyKit"])],
    dependencies: [.package(path: "../../Packages/BACKit"), .package(path: "../../Packages/NightKit")],
    targets: [
        .target(name: "TrophyKit", dependencies: [.product(name: "BACKit", package: "BACKit"),
                                                   .product(name: "NightKit", package: "NightKit")]),
        .testTarget(name: "TrophyKitTests", dependencies: ["TrophyKit",
                                                            .product(name: "BACKit", package: "BACKit"),
                                                            .product(name: "NightKit", package: "NightKit")]),
    ]
)

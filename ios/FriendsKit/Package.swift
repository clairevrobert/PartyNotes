// swift-tools-version:5.9
import PackageDescription

// Stretch 1 logic with no UI, Firebase or network: username rules, friend request and
// friendship batches, invites, and night summaries (peak level). Writes come back as
// NightKit.FirestoreWrite lists, like NightSync does; the app turns a list into one batch.
let package = Package(
    name: "FriendsKit",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [.library(name: "FriendsKit", targets: ["FriendsKit"])],
    dependencies: [.package(path: "../../Packages/BACKit"), .package(path: "../../Packages/NightKit")],
    targets: [
        .target(name: "FriendsKit", dependencies: [.product(name: "BACKit", package: "BACKit"),
                                                    .product(name: "NightKit", package: "NightKit")]),
        .testTarget(name: "FriendsKitTests", dependencies: ["FriendsKit",
                                                             .product(name: "BACKit", package: "BACKit"),
                                                             .product(name: "NightKit", package: "NightKit")]),
    ]
)

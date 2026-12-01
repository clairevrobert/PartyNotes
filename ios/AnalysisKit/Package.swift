// swift-tools-version:5.9
import PackageDescription

// Phase 3 logic with no UI, Firebase, or network: response parser, container and
// servings rules, drink drafts and corrections, image prep, replay analyzer, and
// the check B scorer. Grams always come from BACKit.grams.
let package = Package(
    name: "AnalysisKit",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [.library(name: "AnalysisKit", targets: ["AnalysisKit"])],
    dependencies: [.package(path: "../../Packages/BACKit")],
    targets: [
        .target(name: "AnalysisKit", dependencies: [.product(name: "BACKit", package: "BACKit")]),
        .executableTarget(name: "CheckBEval", dependencies: ["AnalysisKit",
                                                              .product(name: "BACKit", package: "BACKit")]),
        .testTarget(name: "AnalysisKitTests", dependencies: ["AnalysisKit",
                                                             .product(name: "BACKit", package: "BACKit")]),
    ]
)

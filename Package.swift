// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "rate",
    platforms: [.macOS(.v27), .iOS(.v27), .tvOS(.v27), .watchOS(.v27), .visionOS(.v27)],
    products: [.library(name: "Rate", targets: ["Rate"])],
    dependencies: [
        .package(url: "https://github.com/rule-codes/cardinal", branch: "main"),
        .package(url: "https://github.com/rule-codes/clock", branch: "main"),
        .package(url: "https://github.com/rule-codes/lock", branch: "main"),
        .package(url: "https://github.com/rule-codes/rational", branch: "main"),
    ],
    targets: [
        .target(
            name: "Rate",
            dependencies: [
                .product(name: "Cardinal", package: "cardinal"),
                .product(name: "Clock Concurrency", package: "clock"),
                .product(name: "Lock", package: "lock"),
                .product(name: "Rational", package: "rational"),
            ]
        ),
        .testTarget(
            name: "Rate Tests",
            dependencies: [
                .product(name: "Clock Concurrency", package: "clock"),
                .target(name: "Rate"),
            ]
        ),
    ],
    swiftLanguageModes: [.v6]
)

for target in package.targets where ![.system, .binary, .plugin, .macro].contains(target.type) {
    target.swiftSettings =
        (target.swiftSettings ?? []) + [
            .strictMemorySafety(),
            .enableUpcomingFeature("ExistentialAny"),
            .enableUpcomingFeature("InternalImportsByDefault"),
            .enableUpcomingFeature("MemberImportVisibility"),
            .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
            .enableUpcomingFeature("InferIsolatedConformances"),
            .enableExperimentalFeature("Lifetimes"),
            .treatAllWarnings(as: .error),
        ]
}

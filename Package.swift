// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "dejaview",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "DejaViewCore", targets: ["DejaViewCore"]),
        .library(name: "DejaViewSystem", targets: ["DejaViewSystem"]),
        .executable(name: "dejaview", targets: ["dejaview"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser.git", from: "1.3.0"),
        // Test-only. On bare Command Line Tools (no full Xcode) the toolchain does
        // not vend the `Testing` module, so it must come from the package. The
        // product binary depends only on swift-argument-parser.
        .package(url: "https://github.com/apple/swift-testing.git", from: "0.10.0"),
    ],
    targets: [
        .target(name: "DejaViewCore"),
        .target(name: "DejaViewSystem", dependencies: ["DejaViewCore"]),
        // Shared test doubles, usable by BOTH test targets (test targets cannot
        // import each other, so reusable fakes must live in a real library target).
        .target(name: "DejaViewTestSupport", dependencies: ["DejaViewCore"]),
        .executableTarget(
            name: "dejaview",
            dependencies: [
                "DejaViewCore",
                "DejaViewSystem",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ]
        ),
        .testTarget(name: "DejaViewCoreTests", dependencies: ["DejaViewCore", "DejaViewTestSupport", .product(name: "Testing", package: "swift-testing")]),
        .testTarget(name: "DejaViewSystemTests", dependencies: ["DejaViewSystem", "DejaViewCore", "DejaViewTestSupport", .product(name: "Testing", package: "swift-testing")]),
    ]
)

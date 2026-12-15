// swift-tools-version: 6.2
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "Razor",
    platforms: [.macOS(.v26)],
    products: [
        // Products define the executables and libraries a package produces, making them visible to other packages.
        .library(
            name: "Razor",
            targets: ["Razor"]
        ),
        .executable(
            name: "RazorDemo",
            targets: ["RazorDemo"]
        )
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-nio.git", from: "2.0.0")
    ],
    targets: [
        // MARK: - Framework

        .target(
            name: "Razor",
            dependencies: [
                "RazorCore",
                "RazorHTTP",
                "RazorRouting",
                "RazorModules"
            ]
        ),
        .target(
            name: "RazorCore",
            dependencies: [
                "RazorHTTP",
                "RazorRouting"
            ]
        ),
        .target(
            name: "RazorHTTP",
            dependencies: [
                .product(name: "NIOCore", package: "swift-nio"),
                .product(name: "NIOPosix", package: "swift-nio"),
                .product(name: "NIOHTTP1", package: "swift-nio")
            ]
        ),
        .target(
            name: "RazorRouting",
            dependencies: [
                "RazorHTTP"
            ]
        ),
        .target(
            name: "RazorModules",
            dependencies: [
                "RazorCore",
                "RazorRouting"
            ]
        ),
        .target(
            name: "RazorConsole",
            dependencies: [
                "RazorCore",
                "RazorRouting"
            ]
        ),
        .target(
            name: "RazorInertia",
            dependencies: [
                "RazorHTTP"
            ]
        ),
        .target(
            name: "RazorJavaScript"
        ),

        // MARK: - Demo

        .executableTarget(
            name: "RazorDemo",
            dependencies: [
                "Razor",
                "RazorCore",
                .product(name: "NIOCore", package: "swift-nio"),
                .product(name: "NIOHTTP1", package: "swift-nio")
            ]
        ),

        // MARK: - Test support

        .target(
            name: "RazorTestSupport",
            dependencies: [
                "RazorCore",
                "RazorHTTP",
                "RazorRouting",
                "RazorModules"
            ],
            path: "Tests/RazorTestSupport"
        ),

        // MARK: - Tests

        .testTarget(
            name: "RazorCoreTests",
            dependencies: ["RazorCore", "RazorRouting"]
        ),
        .testTarget(
            name: "RazorHTTPTests",
            dependencies: [
                "RazorHTTP",
                .product(name: "NIOCore", package: "swift-nio"),
                .product(name: "NIOEmbedded", package: "swift-nio")
            ]
        ),
        .testTarget(
            name: "RazorRoutingTests",
            dependencies: ["RazorRouting", "RazorHTTP"]
        ),
        .testTarget(
            name: "RazorModulesTests",
            dependencies: ["RazorModules"]
        ),
        .testTarget(
            name: "RazorConsoleTests",
            dependencies: ["RazorConsole"]
        ),
        .testTarget(
            name: "RazorInertiaTests",
            dependencies: ["RazorInertia"]
        ),
        .testTarget(
            name: "RazorJavaScriptTests",
            dependencies: ["RazorJavaScript"]
        ),
        .testTarget(
            name: "RazorIntegrationTests",
            dependencies: [
                "Razor",
                "RazorRouting",
                "RazorModules",
                "RazorTestSupport"
            ]
        )
    ]
)

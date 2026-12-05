// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "TokenMini",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.9.4")
    ],
    targets: [
        .target(name: "CZstd", path: "Sources/CZstd", publicHeadersPath: "include"),
        .executableTarget(
            name: "TokenMini",
            dependencies: [
                "CZstd",
                .product(name: "Sparkle", package: "Sparkle")
            ],
            path: "Sources/TokenMini",
            resources: [.copy("AIUsage/CommunityPrices.json"), .copy("Localization/Translations.json")],
            linkerSettings: [
                .linkedFramework("SwiftUI"),
                .linkedFramework("AppKit"),
                .linkedFramework("IOKit"),
                .linkedFramework("Charts"),
                .linkedLibrary("sqlite3"),
                .linkedFramework("Security"),
                .linkedFramework("LocalAuthentication"),
                .linkedFramework("Network"),
                .linkedFramework("CryptoKit"),
                .unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])
            ]
        ),
        .testTarget(
            name: "TokenMiniTests",
            dependencies: ["TokenMini"],
            path: "tests/TokenMiniTests"
        )
    ]
)

// swift-tools-version: 6.2
import PackageDescription

// Compiles the app's own source files (symlinked in Sources/OutputBaseline/App)
// with the same language settings as the Xcode project.
let package = Package(
    name: "OutputBaseline",
    platforms: [.macOS(.v13)],
    dependencies: [
        .package(url: "https://github.com/Joshua-Wise/MailboxKit.git", exact: "0.1.0")
    ],
    targets: [
        .executableTarget(
            name: "OutputBaseline",
            dependencies: [
                .product(name: "MailboxKit", package: "MailboxKit"),
                .product(name: "MailboxKitAppKit", package: "MailboxKit")
            ],
            swiftSettings: [
                .swiftLanguageMode(.v5),
                .defaultIsolation(MainActor.self),
                .enableUpcomingFeature("MemberImportVisibility")
            ]
        )
    ]
)

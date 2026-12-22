// swift-tools-version: 6.2
import PackageDescription

// Compiles the app's own source files (symlinked in Sources/OutputBaseline/App)
// with the same language settings as the Xcode project.
let package = Package(
    name: "OutputBaseline",
    platforms: [.macOS(.v13)],
    dependencies: [
        .package(path: "../../../MailboxKit")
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

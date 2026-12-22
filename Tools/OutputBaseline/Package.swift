// swift-tools-version: 6.2
import PackageDescription

// Compiles the app's own source files (symlinked in Sources/OutputBaseline/App)
// with the same language settings as the Xcode project.
let package = Package(
    name: "OutputBaseline",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "OutputBaseline",
            swiftSettings: [
                .swiftLanguageMode(.v5),
                .defaultIsolation(MainActor.self),
                .enableUpcomingFeature("MemberImportVisibility")
            ]
        )
    ]
)

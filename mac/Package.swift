// swift-tools-version: 6.2
import PackageDescription

let strict: [SwiftSetting] = [.treatAllWarnings(as: .error)]

func feature(_ name: String) -> Target {
    .target(
        name: name,
        dependencies: ["Bridge", "Clock", "Design", "Library", "Preferences", "Desktop"],
        swiftSettings: strict
    )
}

let features = [
    "Home", "MenuBar", "RecordingWindow", "SettingsPane", "Toast", "VocabularyPane", "Welcome",
]

let package = Package(
    name: "Undertone",
    platforms: [.macOS(.v26)],
    products: [.executable(name: "Undertone", targets: ["App"])],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.11.0")
    ],
    targets: [
        .systemLibrary(name: "undertone_bridgeFFI", path: "Generated/FFI"),
        .target(
            name: "Bridge",
            dependencies: ["undertone_bridgeFFI"],
            path: "Generated/Bridge",
            linkerSettings: [.unsafeFlags(["-LGenerated/Library", "-lundertone_bridge"])]
        ),
        .target(name: "Clock", swiftSettings: strict),
        .target(
            name: "Updates",
            dependencies: ["Desktop", .product(name: "Sparkle", package: "Sparkle")],
            swiftSettings: strict
        ),
        .target(name: "Library", dependencies: ["Bridge", "Clock"], swiftSettings: strict),
        .executableTarget(name: "IconMaker", dependencies: ["Design"], swiftSettings: strict),
        .target(name: "Desktop", dependencies: ["Clock"], swiftSettings: strict),
        .target(name: "Preferences", dependencies: ["Desktop"], swiftSettings: strict),
        .target(name: "Design", dependencies: ["Desktop"], swiftSettings: strict),
        .executableTarget(
            name: "App",
            dependencies: [
                "Bridge", "Clock", "Design", "Library", "Preferences", "Desktop", "Updates",
            ]
                + features.map { .byName(name: $0) },
            swiftSettings: strict,
            linkerSettings: [
                .unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])
            ]
        ),
        .testTarget(
            name: "DesktopTests", dependencies: ["Clock", "Desktop"], swiftSettings: strict),
        .testTarget(
            name: "LibraryTests", dependencies: ["Bridge", "Library"], swiftSettings: strict),
        .testTarget(name: "PreferencesTests", dependencies: ["Preferences"], swiftSettings: strict),
        .testTarget(
            name: "GalleryTests",
            dependencies: ["Bridge", "Design", "Desktop", "Library", "Preferences"]
                + features.map { .byName(name: $0) },
            swiftSettings: strict
        ),
    ] + features.map(feature)
)

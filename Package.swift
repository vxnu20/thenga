// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "Thenga",
    platforms: [.macOS(.v15)],
    targets: [
        .executableTarget(
            name: "Thenga",
            path: "Sources/Thenga",
            swiftSettings: [.unsafeFlags(["-Osize"])],
            linkerSettings: [.linkedLibrary("sqlite3")]
        )
    ],
    swiftLanguageModes: [.v5]
)

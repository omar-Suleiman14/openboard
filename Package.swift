// swift-tools-version: 6.2
import Foundation
import PackageDescription

let packageRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().path
let rustCoreLibrary = "\(packageRoot)/core/target/release/libopenboard_core.a"
let releaseOptimization = ProcessInfo.processInfo.environment["OPENBOARD_SWIFT_OPTIMIZE"] ?? "-Osize"

let package = Package(
    name: "OpenBoard",
    platforms: [.macOS(.v15)],
    targets: [
        .target(
            name: "OpenBoardCoreFFI",
            linkerSettings: [
                .unsafeFlags([rustCoreLibrary]),
                .linkedLibrary("iconv"),
                .linkedLibrary("sqlite3"),
            ]
        ),
        .target(
            name: "OpenBoardCore",
            dependencies: ["OpenBoardCoreFFI"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "OpenBoard",
            dependencies: ["OpenBoardCore"],
            swiftSettings: [
                .defaultIsolation(MainActor.self),
                .unsafeFlags([releaseOptimization], .when(configuration: .release)),
            ]
        ),
    ]
)

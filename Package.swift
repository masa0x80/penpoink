// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Penpoink",
    platforms: [.macOS("15.4")],
    targets: [
        // OS の UI に依存しないロジック
        .target(name: "PenpoinkCore"),
        // AppKit / SwiftUI によるアプリ本体
        .executableTarget(
            name: "Penpoink",
            dependencies: ["PenpoinkCore"],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        .testTarget(name: "PenpoinkCoreTests", dependencies: ["PenpoinkCore"]),
        .testTarget(
            name: "PenpoinkTests",
            dependencies: ["Penpoink", "PenpoinkCore"],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
    ]
)

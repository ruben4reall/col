// swift-tools-version: 6.0
import PackageDescription

// The wheel: drag a file, tap a key, and drop it on a petal to convert it, edit it or send it on its way.
//
// `WheelEngine` is the work behind the petals: the conversions, the tools and their editors. Most of its code comes
// from YummyOrange (github.com/furqan4545/yummyorange, MIT, Copyright (c) 2026 Epoxlab LLC; its licence is in
// THIRD-PARTY-NOTICES.md), version 1.0.20, kept in its own language mode. Changes made here:
// - only the engine: YummyOrange's app, menu, updater, wheel, shelf, iPhone companion, video downloads and self-tests
//   stay out;
// - `Host/` is Col's: the jobs and how one is stopped, what they report to the island, the petals as Settings lists
//   them, and Col's own build of ffmpeg, fetched when a petal first needs it;
// - the texts go through `tr`, so they follow Col's languages.
//
// `WheelUI` is Col's own: the gesture, the wheel and its motion.
let package = Package(
    name: "WheelKit",
    defaultLocalization: "en",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "WheelEngine", targets: ["WheelEngine"]),
        .library(name: "WheelUI", targets: ["WheelUI"]),
    ],
    targets: [
        .target(name: "WheelEngine", resources: [.process("Resources")], swiftSettings: [.swiftLanguageMode(.v5)]),
        .target(name: "WheelUI", dependencies: ["WheelEngine"]),
        .testTarget(name: "WheelEngineTests", dependencies: ["WheelEngine"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(name: "WheelUITests", dependencies: ["WheelUI", "WheelEngine"]),
    ]
)

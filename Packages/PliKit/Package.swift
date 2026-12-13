// swift-tools-version: 6.2
import PackageDescription

// Pli, the fold of the desktop when the lid closes, as one of Col's options. The code comes from Pli
// (github.com/ruben4reall/pli, Packages/PliKit, release 1.1.0), which stays an app of its own; changes made here:
// - built for macOS 14, Col's own minimum: the lid sensor's lock is an `OSAllocatedUnfairLock` instead of a `Mutex`,
//   and `PliScenes`, the standalone app's scenes, is marked for macOS 26. Col only turns the fold on from macOS 26.
// - `LaunchOptions.hosted`: inside Col, Pli leaves the Dock icon, the login item and the updates to Col, and its
//   Settings drop the rows for them.
// - without Screen Recording, the wallpaper folds in the desktop's place (`SurfaceConfiguration.foldsWallpaper`), where
//   the Pli app only blurs; Basic mode stays for who chooses it. Col says where the wallpaper is
//   (`WallpaperProvider.Pictures`), so that nothing asks for a folder.
// - Pli's settings are drawn by Col (Settings, Pli): the MacBook of the preview is public for it, and the words it
//   shows are translated in `PliUI`'s catalog.
// - without the `pli-render` tool, which only renders frames for Pli's site, nor the tests that check the Pli app's
//   own project (its Sparkle feed, its dependencies).
// Its tests were written for macOS 26 and are compiled for it, as TiroirKit's are: run them with the native build
// system, `swift test --build-system native --package-path Packages/PliKit`.
#if arch(arm64)
let testTriple = "arm64-apple-macosx26.0"
#else
let testTriple = "x86_64-apple-macosx26.0"
#endif
let testSettings: [SwiftSetting] = [.unsafeFlags(["-target", testTriple])]

let package = Package(
    name: "PliKit",
    defaultLocalization: "en",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "PliCore", targets: ["PliCore"]),
        .library(name: "PliRender", targets: ["PliRender"]),
        .library(name: "PliSystem", targets: ["PliSystem"]),
        .library(name: "PliUI", targets: ["PliUI"]),
        .library(name: "PliApp", targets: ["PliApp"]),
    ],
    targets: [
        .target(name: "PliCore"),
        .target(name: "PliRender", dependencies: ["PliCore"]),
        .target(name: "PliSystem", dependencies: ["PliCore"]),
        .target(name: "PliUI", dependencies: ["PliCore", "PliRender"], resources: [.process("Resources")]),
        .target(name: "PliApp", dependencies: ["PliCore", "PliRender", "PliSystem", "PliUI"]),
        .testTarget(name: "PliCoreTests", dependencies: ["PliCore"], swiftSettings: testSettings),
        .testTarget(name: "PliRenderTests", dependencies: ["PliRender", "PliCore"], swiftSettings: testSettings),
        .testTarget(name: "PliSystemTests", dependencies: ["PliSystem", "PliCore"], swiftSettings: testSettings),
        .testTarget(name: "PliUITests", dependencies: ["PliUI", "PliRender", "PliCore"], swiftSettings: testSettings),
        .testTarget(name: "PliAppTests", dependencies: ["PliApp", "PliUI", "PliSystem", "PliRender", "PliCore"], swiftSettings: testSettings),
    ]
)

// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ColKit",
    defaultLocalization: "en",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "ColCore", targets: ["ColCore"]),
        .library(name: "ColShell", targets: ["ColShell"]),
        .library(name: "ColPrompter", targets: ["ColPrompter"]),
        .library(name: "ColClockFaces", targets: ["ColClockFaces"]),
    ],
    dependencies: [
        // The menu bar option's drawers, from Tiroir (macOS 26 and later; nothing of them runs while the option is off).
        .package(path: "../TiroirKit"),
        // Pli's fold of the desktop as the lid closes (on from macOS 26 only; nothing of it runs while it is off).
        .package(path: "../PliKit"),
    ],
    targets: [
        // Geometry and interaction rules, free of AppKit so they run under `swift test`.
        .target(name: "ColCore"),
        // The prompter: its window in the notch, speech, the library of scripts, the phone remote.
        .target(name: "ColPrompter", dependencies: ["ColCore"], resources: [.process("Resources")]),
        // The clocks of the screen saver, drawn alike in the saver and in the settings. The saver compiles these same
        // files into its own bundle (project.yml): nothing here may need the rest of Col.
        .target(name: "ColClockFaces"),
        // The window, the island's drawing and its motion.
        .target(name: "ColShell", dependencies: [
            "ColCore", "ColPrompter", "ColClockFaces",
            .product(name: "TiroirApp", package: "TiroirKit"),
            .product(name: "TiroirUI", package: "TiroirKit"),
            .product(name: "TiroirSystem", package: "TiroirKit"),
            .product(name: "TiroirCore", package: "TiroirKit"),
            .product(name: "PliApp", package: "PliKit"),
            .product(name: "PliUI", package: "PliKit"),
        ], resources: [.process("Resources")]),
        .testTarget(name: "ColCoreTests", dependencies: ["ColCore"]),
        .testTarget(name: "ColShellTests", dependencies: ["ColCore", "ColShell", .product(name: "TiroirCore", package: "TiroirKit")]),
        .testTarget(name: "ColClockFacesTests", dependencies: ["ColClockFaces"]),
        .testTarget(name: "ColPrompterTests", dependencies: ["ColCore", "ColPrompter"]),
    ]
)

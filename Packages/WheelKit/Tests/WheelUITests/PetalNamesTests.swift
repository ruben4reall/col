import AppKit
import Foundation
import Testing
@testable import WheelUI

/// The petals' names, in the eleven languages Col speaks.
@MainActor struct PetalNamesTests {
    private static let names = [
        "Add Background…", "Add Frame…", "Add Password", "Adjust…", "AirDrop", "Annotate…",
        "Bleep…", "Channels…", "Collage…", "Compress", "Compress to…", "Copy",
        "Copy Path", "Crop…", "Edit PDF…", "Even Volume", "Extract", "Extract Audio",
        "Extract Text", "Half Size", "Make PDF", "Merge", "Merge PDF", "Move",
        "Mute", "Organize…", "Read QR Code", "Redact…", "Remove Password", "Resize…",
        "Rotate", "Show in Finder", "Slide Text", "Speed…", "Split…", "Split Pages",
        "Strip Metadata", "Terminal", "Trim…", "Visualize…",
    ]

    private func catalogue() throws -> [String: [String: [String: [String: [String: String]]]]] {
        struct Catalogue: Decodable {
            struct Entry: Decodable { var localizations: [String: [String: [String: String]]]? }
            var strings: [String: Entry]
        }
        let package = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let file = package.appending(path: "Sources/WheelEngine/Resources/Localizable.xcstrings")
        let read = try JSONDecoder().decode(Catalogue.self, from: Data(contentsOf: file))
        return read.strings.mapValues { ["localizations": $0.localizations ?? [:]] }
    }

    /// A name may lean on the edge of a petal at the side of the ring, never in every place.
    @Test func everyNameFitsAFullRing() throws {
        let strings = try catalogue()
        let layout = WheelLayout(count: 8)
        for language in ["en", "fr", "de", "nl", "it", "es", "pt-BR", "ja", "ko", "zh-Hans", "zh-Hant"] {
            for name in Self.names {
                let translation = strings[name]?["localizations"]?[language]?["stringUnit"]?["value"]
                #expect(language == "en" || translation != nil, "\(name) is missing in \(language)")
                let title = (translation ?? name).replacingOccurrences(of: "…", with: "")
                let item = WheelItem(id: name, title: title, symbol: "photo")
                let fitting = layout.petals.indices.filter { place in
                    var fits = false
                    _ = WheelLabel.draw(item, holds: { boxes in
                        let held = layout.holds(boxes, in: place)
                        if held { fits = true }
                        return held
                    }, scale: 1)
                    return fits
                }
                #expect(fitting.count >= 3, "\(title) (\(language)) is too long for a petal")
            }
        }
    }
}

import ColCore
import Foundation

/// Turns what the readings say into what the icon draws.
@MainActor
enum OneIconComposer {
    static func face(_ setup: OneIconSetup, readings: MacReadings) -> OneIconFace {
        var face = OneIconFace()
        if let reading = setup.ring {
            let value = readings[reading]
            face.ring = value.isOff && reading != .battery ? 0 : value.fraction ?? 0
            if setup.showsFigure { face.figure = figure(value) }
            face.showsBolt = setup.showsBolt && reading == .battery && value.isPlugged
            face.stops = stops(setup.colour, for: reading, value)
        }
        face.centre = setup.centre.map { glyph($0, readings: readings) }
        face.dots = setup.dots.map { readings[$0].litDots }
        // Everything taken out: an empty ring still says where the icon is.
        if face.ring == nil, face.centre == nil, face.dots == nil { face.ring = 0 }
        return face
    }

    /// The ring opens for three characters at most: a longer figure stays out of it.
    private static func figure(_ value: ReadingValue) -> String? { value.figure.flatMap { $0.count <= 3 ? $0 : nil } }

    static func stops(_ colour: OneIconColour, for reading: MacReading, _ value: ReadingValue) -> [RGBA] {
        switch colour {
        case .automatic: OneIconColour.automatic(reading, value).map { [$0, $0] } ?? []
        case .accent: [Theme.accentRGBA, Theme.accentRGBA]
        default: colour.stops
        }
    }

    /// A reading in the icon's centre, or standing alone: its symbol when the symbol tells, its figure when only the
    /// figure does.
    static func glyph(_ reading: MacReading, readings: MacReadings, alone: Bool = false) -> OneIconFace.Glyph {
        let value = readings[reading]
        switch reading {
        case .wifi:
            if value.isOff, readings.wifi.way == .cable { return .symbol("cable.connector") }
            if readings.wifi.status.exists, !readings.wifi.status.isOn { return .symbol("wifi.slash") }
            return .symbol("wifi", variable: value.fraction ?? 0)
        case .bluetooth: return .bluetooth(isOn: !value.isOff)
        case .volume:
            guard let fraction = value.fraction else { return .symbol("speaker.wave.2.fill") }
            return .symbol(SystemGlyphs.volume(level: fraction, muted: value.isOff))
        case .network: return .symbol("arrow.up.arrow.down")
        case .battery, .memory, .processor, .disk:
            if alone { return .symbol(reading.symbol) }
            return value.figure.map { .figure($0) } ?? .symbol(reading.symbol)
        }
    }

    static func segments(_ readings: [MacReading], from model: MacReadings) -> [OneIconSegment] {
        readings.map { reading in
            let value = model[reading]
            switch reading {
            case .battery where value.fraction != nil:
                return OneIconSegment(reading: reading, content: .battery(
                    level: value.fraction ?? 0, figure: value.figure ?? "", isPlugged: value.isPlugged,
                    tint: OneIconColour.automatic(.battery, value)))
            // Their symbol says it all, as in the menu bar.
            case .battery, .wifi, .volume:
                return OneIconSegment(reading: reading, content: .glyph(glyph(reading, readings: model, alone: true), text: nil))
            case .bluetooth:
                return OneIconSegment(reading: reading, content: .glyph(glyph(reading, readings: model), text: value.fraction.map(MacReadings.percent)))
            case .network, .memory, .processor, .disk:
                return OneIconSegment(reading: reading, content: .glyph(glyph(reading, readings: model, alone: true), text: value.text))
            }
        }
    }

    /// The icon for a moment: what just changed takes the ring and the centre, the dots stay.
    static func moment(_ reading: MacReading, symbol: String?, setup: OneIconSetup, readings: MacReadings) -> OneIconFace {
        let value = readings[reading]
        var face = face(setup, readings: readings)
        face.ring = value.isOff ? 0 : value.fraction ?? 0
        face.figure = setup.showsFigure ? figure(value) : nil
        face.showsBolt = false
        face.stops = stops(setup.colour, for: reading, value)
        face.centre = symbol.map { .symbol($0) }
            ?? (reading == .battery ? .symbol(value.isPlugged ? "bolt.fill" : "battery.50percent") : glyph(reading, readings: readings))
        return face
    }

    /// The icon in words, for VoiceOver and for the pointer when the icon does not unfold.
    static func words(_ setup: OneIconSetup, readings: MacReadings) -> String {
        [setup.ring, setup.centre, setup.dots].compactMap { $0 }.map { "\($0.title) \(readings[$0].text)" }.joined(separator: ", ")
    }
}

extension MacReading {
    /// The reading's name, in the person's language.
    var title: String {
        switch self {
        case .battery: String(localized: "Battery", bundle: .module)
        case .wifi: String(localized: "Wi-Fi", bundle: .module)
        case .bluetooth: String(localized: "Bluetooth", bundle: .module)
        case .volume: String(localized: "Volume", bundle: .module)
        case .network: String(localized: "Network activity", bundle: .module)
        case .memory: String(localized: "Memory", bundle: .module)
        case .processor: String(localized: "Processor", bundle: .module)
        case .disk: String(localized: "Disk", bundle: .module)
        }
    }
}

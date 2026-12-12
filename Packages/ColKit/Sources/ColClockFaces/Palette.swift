import AppKit

extension ClockColour {
    /// The dial of a wall clock, at its centre and at its edge.
    var dial: (centre: Tone, edge: Tone) {
        switch self {
        case .midnight: (Tone(0.13, 0.27, 0.50), Tone(0.02, 0.05, 0.13))
        case .black: (Tone(0.17, 0.175, 0.185), Tone(0.025, 0.025, 0.03))
        case .silver: (Tone(0.93, 0.93, 0.92), Tone(0.70, 0.71, 0.72))
        case .green: (Tone(0.10, 0.33, 0.25), Tone(0.012, 0.075, 0.055))
        case .salmon: (Tone(0.93, 0.68, 0.55), Tone(0.71, 0.45, 0.34))
        case .burgundy: (Tone(0.42, 0.09, 0.14), Tone(0.10, 0.012, 0.03))
        }
    }

    /// Whether the dial asks for dark print.
    var isLight: Bool { self == .silver || self == .salmon }

    var print: Tone { isLight ? Tone(0.10, 0.10, 0.12) : Tone(0.93, 0.94, 0.95) }

    /// The cards of the flip clock, and the figures on them.
    var card: (face: Tone, figure: Tone) {
        switch self {
        case .midnight: (Tone(0.07, 0.13, 0.25), Tone(0.90, 0.94, 1.0))
        case .black: (Tone(0.105, 0.105, 0.11), Tone(0.93, 0.93, 0.92))
        case .silver: (Tone(0.89, 0.89, 0.875), Tone(0.09, 0.09, 0.10))
        case .green: (Tone(0.05, 0.17, 0.13), Tone(0.90, 0.96, 0.90))
        case .salmon: (Tone(0.90, 0.64, 0.51), Tone(0.15, 0.08, 0.06))
        case .burgundy: (Tone(0.26, 0.05, 0.085), Tone(0.98, 0.92, 0.90))
        }
    }

    /// The large figures, at their top and at their foot. Black would not show on a black screen: it is a grey.
    var figures: (top: Tone, foot: Tone) {
        switch self {
        case .midnight: (Tone(0.56, 0.75, 1.0), Tone(0.17, 0.37, 0.82))
        case .black: (Tone(0.52, 0.53, 0.55), Tone(0.27, 0.275, 0.29))
        case .silver: (Tone(1, 1, 1), Tone(0.72, 0.73, 0.76))
        case .green: (Tone(0.62, 0.95, 0.72), Tone(0.12, 0.60, 0.42))
        case .salmon: (Tone(1.0, 0.80, 0.66), Tone(0.94, 0.48, 0.35))
        case .burgundy: (Tone(1.0, 0.52, 0.55), Tone(0.72, 0.10, 0.22))
        }
    }

    /// The swatch the settings show for a face.
    public func swatch(on face: ClockFace) -> NSColor {
        let tone = switch face {
        case .flip: card.face
        case .giant: figures.top.mixed(with: figures.foot, 0.5)
        default: dial.centre.mixed(with: dial.edge, 0.25)
        }
        return NSColor(cgColor: tone.cg()) ?? .gray
    }
}

extension ClockGlow {
    var tone: Tone {
        switch self {
        case .green: Tone(0.48, 1.0, 0.62)
        case .blue: Tone(0.36, 0.80, 1.0)
        case .orange: Tone(1.0, 0.62, 0.26)
        }
    }

    public var swatch: NSColor { NSColor(cgColor: tone.cg()) ?? .green }
}

/// The paint of the markers and the hands by daylight.
let lumeByDay = Tone(0.90, 0.92, 0.86)

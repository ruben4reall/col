import AppKit

/// How the wheel is painted.
public enum WheelStyle: String, CaseIterable, Sendable {
    /// Frosted glass that takes the colours behind it, light or dark as the Mac is.
    case glass
    /// The island's black.
    case black
}

struct WheelLook {
    var material: NSVisualEffectView.Material
    /// Over the frosted glass, between the petals.
    var veil: CGColor
    var petal: CGColor
    var edge: CGColor
    var ink: CGColor
    var capsule: CGColor
    var shadow: Float
    var accent: [CGColor]
    var accentInk: CGColor

    static func of(_ style: WheelStyle, dark: Bool, accent: NSColor) -> WheelLook {
        let strong = accent.usingColorSpace(.sRGB) ?? accent
        let lit = strong.blended(withFraction: 0.22, of: .white) ?? strong
        let accents = [lit.cgColor, strong.cgColor]
        switch (style, dark) {
        case (.black, _):
            return WheelLook(material: .hudWindow, veil: CGColor(gray: 0, alpha: 0.86), petal: CGColor(gray: 1, alpha: 0.13),
                             edge: CGColor(gray: 1, alpha: 0.10), ink: CGColor(gray: 1, alpha: 0.94), capsule: CGColor(gray: 0, alpha: 0.72),
                             shadow: 0.5, accent: accents, accentInk: .white)
        case (.glass, true):
            return WheelLook(material: .hudWindow, veil: CGColor(gray: 0, alpha: 0.18), petal: CGColor(gray: 1, alpha: 0.15),
                             edge: CGColor(gray: 1, alpha: 0.16), ink: CGColor(gray: 1, alpha: 0.95), capsule: CGColor(gray: 0.1, alpha: 0.62),
                             shadow: 0.45, accent: accents, accentInk: .white)
        case (.glass, false):
            return WheelLook(material: .popover, veil: CGColor(gray: 0.45, alpha: 0.20), petal: CGColor(gray: 1, alpha: 0.62),
                             edge: CGColor(gray: 0, alpha: 0.07), ink: CGColor(gray: 0.06, alpha: 0.92), capsule: CGColor(gray: 1, alpha: 0.78),
                             shadow: 0.28, accent: accents, accentInk: .white)
        }
    }
}

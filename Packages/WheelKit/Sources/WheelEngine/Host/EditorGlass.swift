import AppKit

/// The look the editors share: one sheet of frosted glass from the title bar down, the picture on a slightly darker
/// field, the panels straight on the glass.
enum EditorGlass {
    /// Puts `content` on the glass of `window`, under its toolbar. With Reduce Transparency on, AppKit makes the glass
    /// solid by itself.
    static func dress(_ window: NSWindow, content: NSView) {
        window.styleMask.insert(.fullSizeContentView)
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.isOpaque = false
        window.backgroundColor = .clear
        let glass = NSVisualEffectView(frame: CGRect(origin: .zero, size: window.contentRect(forFrameRect: window.frame).size))
        glass.material = .hudWindow
        glass.blendingMode = .behindWindow
        glass.state = .active
        window.contentView = glass
        content.translatesAutoresizingMaskIntoConstraints = false
        glass.addSubview(content)
        guard let free = window.contentLayoutGuide as? NSLayoutGuide else { return }
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: free.topAnchor),
            content.leadingAnchor.constraint(equalTo: glass.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: glass.trailingAnchor),
            content.bottomAnchor.constraint(equalTo: glass.bottomAnchor),
        ])
    }
}

/// The editors' accent: the one the person chose for the Mac, read when drawn so that it follows a change.
enum EditorAccent {
    static var plain: NSColor { .controlAccentColor }
    /// Lighter, for dark backgrounds.
    static var light: NSColor { NSColor(name: nil) { _ in mix(.controlAccentColor, .white, 0.24) } }
    /// Deeper, for a pressed handle and for outlines on light backgrounds.
    static var deep: NSColor { NSColor(name: nil) { _ in mix(.controlAccentColor, .black, 0.28) } }
    /// On the window itself.
    static var onWindow: NSColor {
        NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? mix(.controlAccentColor, .white, 0.24) : .controlAccentColor }
    }

    private static func mix(_ a: NSColor, _ b: NSColor, _ t: CGFloat) -> NSColor {
        let x = a.usingColorSpace(.sRGB) ?? a, y = b.usingColorSpace(.sRGB) ?? b
        return NSColor(srgbRed: x.redComponent + (y.redComponent - x.redComponent) * t,
                       green: x.greenComponent + (y.greenComponent - x.greenComponent) * t,
                       blue: x.blueComponent + (y.blueComponent - x.blueComponent) * t, alpha: 1)
    }
}

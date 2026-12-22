import CoreGraphics

/// Where the camera housing sits at the top of a screen, in points.
public struct NotchMetrics: Equatable, Sendable {
    public var width: CGFloat
    public var height: CGFloat
    /// Horizontal centre of the notch, measured from the screen's left edge.
    public var centerX: CGFloat
    /// False when the screen has no notch and Col draws the whole island itself.
    public var isHardware: Bool
    /// Set when the camera sits in a hole of the screen, as on the MacBook Pro with a touch display, rather than in a
    /// notch. `width` is then what the island keeps clear around it, and `height` the whole menu bar.
    public var hole: Hole?

    /// A camera in a hole of the screen. macOS draws an island of its own around it and widens it for its activities:
    /// Col leaves it that room, and floats where it floats.
    public struct Hole: Equatable, Sendable {
        /// Width the menu bar keeps free around the camera: about what macOS's own island takes at rest.
        public var width: CGFloat
        /// Distance from the top edge down to the island, and from the island down to the end of the menu bar.
        public var inset: CGFloat

        public init(width: CGFloat, inset: CGFloat) {
            self.width = width
            self.inset = inset
        }
    }

    public init(width: CGFloat, height: CGFloat, centerX: CGFloat, isHardware: Bool, hole: Hole? = nil) {
        self.width = width
        self.height = height
        self.centerX = centerX
        self.isHardware = isHardware
        self.hole = hole
    }

    /// A notch is about six times as wide as the safe area is tall, the free space around a hole less than twice. The
    /// proportion tells them apart whatever the size of text chosen in Displays, which scales both.
    static let holeProportion: CGFloat = 3
    /// What the island keeps clear around a hole, as a share of the free space there: room for macOS's island once it
    /// has grown, so nothing Col shows ever sits under it.
    static let holeClearance: CGFloat = 3.1

    static let fallbackWidth: CGFloat = 180
    static let fallbackHeight: CGFloat = 24
    /// The pill's resting width: about the proportions of the iPhone's island, at the height of the menu bar.
    static let pillWidth: CGFloat = 72
    /// Room between the two items of a floating island: it has no camera to keep clear of.
    static let islandMiddle: CGFloat = 32

    /// Reads the notch, or the hole, from what `NSScreen` reports: the safe area's top inset and the two menu bar areas
    /// that flank the camera. A screen without either gets an island centred in its menu bar: the size of a notch, or a
    /// small pill.
    public static func resolve(
        screenWidth: CGFloat,
        safeAreaTop: CGFloat,
        leftAreaWidth: CGFloat?,
        rightAreaWidth: CGFloat?,
        menuBarHeight: CGFloat,
        floating: FloatingStyle = .below
    ) -> NotchMetrics {
        if safeAreaTop > 0, let left = leftAreaWidth, let right = rightAreaWidth {
            let width = screenWidth - left - right
            if width > 0, width < safeAreaTop * holeProportion {
                // The safe area ends where the island does; the menu bar goes on below it by the island's own margin.
                let margin = menuBarHeight > safeAreaTop ? menuBarHeight - safeAreaTop : safeAreaTop / 8
                let inset = min(max(margin.rounded(), 2), 8)
                return NotchMetrics(width: (width * holeClearance).rounded(), height: safeAreaTop + inset, centerX: left + width / 2,
                                    isHardware: true, hole: Hole(width: width, inset: inset))
            }
            if width > 0 {
                return NotchMetrics(width: width, height: safeAreaTop, centerX: left + width / 2, isHardware: true)
            }
        }
        let height = menuBarHeight > 0 ? menuBarHeight : fallbackHeight
        let width = switch floating {
        case .island: islandMiddle
        case .pill: pillWidth
        case .notch, .below: fallbackWidth
        }
        return NotchMetrics(width: width, height: height, centerX: screenWidth / 2, isHardware: false)
    }

    /// The hole of a MacBook Pro with a touch display, at the scale of another Mac's menu bar, to work on the island
    /// around it without one.
    public static func exampleHole(menuBarHeight: CGFloat, screenWidth: CGFloat) -> NotchMetrics {
        // There, the menu bar is 45 points tall, the safe area 40, and the free space around the camera 59 wide.
        let scale = (menuBarHeight > 0 ? menuBarHeight : fallbackHeight) / 45
        let side = (screenWidth - 59 * scale) / 2
        return resolve(screenWidth: screenWidth, safeAreaTop: 40 * scale, leftAreaWidth: side, rightAreaWidth: side, menuBarHeight: 45 * scale)
    }
}

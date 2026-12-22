import CoreGraphics

public enum IslandState: Sendable, Equatable {
    /// Hidden inside the notch.
    case collapsed
    /// The pointer rests on the notch: the island swells slightly to say it is there.
    case peek
    /// Open, showing its content.
    case expanded
}

/// The island's outline: a body hanging from the top edge of the screen, with concave ears where it meets the menu
/// bar and rounded lower corners.
public struct IslandShape: Equatable, Sendable {
    /// Width of the body, ears excluded.
    public var width: CGFloat
    public var height: CGFloat
    /// Radius of the concave fillets joining the body to the top edge.
    public var earRadius: CGFloat
    /// Radius of the two lower corners.
    public var cornerRadius: CGFloat
    /// Distance below the top of the screen. Zero hangs the island from the top edge; more makes it float, rounded
    /// on all four corners, for screens without a notch.
    public var gap: CGFloat
    /// Horizontal shift of the body from the centre of the notch: a wing on one side only pulls it that way.
    public var offset: CGFloat

    public init(width: CGFloat, height: CGFloat, earRadius: CGFloat, cornerRadius: CGFloat, gap: CGFloat = 0, offset: CGFloat = 0) {
        self.width = width
        self.height = height
        self.earRadius = earRadius
        self.cornerRadius = cornerRadius
        self.gap = gap
        self.offset = offset
    }

    public var isFloating: Bool { gap > 0 }

    /// Width including both ears.
    public var outerWidth: CGFloat { isFloating ? width : width + earRadius * 2 }

    /// The same island `rim` points inside its outline: below and on both sides, not along the top edge it hangs from
    /// (a floating island shrinks on all four sides). Its corners are `rim` tighter and it has no ears. The open
    /// island's black core, with the glass showing only on the rim around it.
    public func inset(by rim: CGFloat) -> IslandShape {
        let rim = max(0, rim)
        var shape = self
        shape.width = max(0, width - rim * 2)
        shape.height = max(0, height - rim * (isFloating ? 2 : 1))
        shape.cornerRadius = max(0, cornerRadius - rim)
        shape.earRadius = 0
        if isFloating { shape.gap = gap + rim }
        return shape
    }
}

/// How far the compact island reaches on each side of the camera. Both sides match unless the menu bar leaves room on
/// one side only: then the activity keeps a single wing instead of disappearing.
///
/// When the menu bar leaves no room beside the camera, or cannot be read, the activity goes beneath it instead: the
/// island grows down by a slim strip and never reaches a menu or an icon. `leading` and `trailing` then give the
/// width of the two items inside that strip.
public struct Wings: Equatable, Sendable, ExpressibleByFloatLiteral, ExpressibleByIntegerLiteral {
    public var leading: CGFloat
    public var trailing: CGFloat
    /// The activity sits in a strip beneath the camera rather than beside it.
    public var beneath: Bool

    public init(leading: CGFloat, trailing: CGFloat) {
        self.leading = leading
        self.trailing = trailing
        self.beneath = false
    }

    /// The strip beneath the camera, holding items this wide.
    public static func beneath(leading: CGFloat, trailing: CGFloat) -> Wings {
        var wings = Wings(leading: max(leading, 0), trailing: max(trailing, 0))
        wings.beneath = true
        return wings
    }

    public init(_ both: CGFloat) { self.init(leading: both, trailing: both) }
    public init(floatLiteral value: Double) { self.init(CGFloat(value)) }
    public init(integerLiteral value: Int) { self.init(CGFloat(value)) }

    public static let none = Wings(0)

    public var isEmpty: Bool { !beneath && leading <= 0 && trailing <= 0 }
    /// Only one side has a wing.
    public var isOneSided: Bool { !beneath && (leading > 0) != (trailing > 0) }

    /// Each side kept between zero and the widest a wing may grow. The strip beneath keeps its items as they are.
    func clamped(to maximum: CGFloat) -> Wings {
        if beneath { return self }
        return Wings(leading: min(max(leading, 0), maximum), trailing: min(max(trailing, 0), maximum))
    }
}

/// How big the open island is. Standard matches the proportions of the iPhone's expanded island scaled to a Mac; Small,
/// the default, keeps it close to the notch, a light card rather than a panel.
public enum IslandSize: String, CaseIterable, Sendable, Codable {
    case small, compact, standard, large

    /// Width of the open island and height of its content below the camera, in points.
    public var open: (width: CGFloat, content: CGFloat) {
        switch self {
        case .small: (400, 130)
        case .compact: (440, 140)
        case .standard: (480, 152)
        case .large: (540, 172)
        }
    }

    /// Small shows Compact's pages, drawn smaller: every widget keeps the room it was laid out for, and the island
    /// stays close to the notch.
    public var contentScale: CGFloat { self == .small ? 0.9 : 1 }
}

/// How the island sits on a screen without a notch, where Col draws all of it.
public enum FloatingStyle: String, CaseIterable, Sendable, Codable {
    /// An island that floats, for a Mac with nothing at the top of its screen, such as a MacBook Neo. A capsule inside
    /// the menu bar at rest, it grows and comes forward with an activity, opens into a card clear of every edge, and
    /// slips below the menu bar when an app's menus need its place.
    case island
    /// A small capsule inside the menu bar, clear of the top edge, the way the iPhone's island sits in its status bar.
    case pill
    /// A notch drawn by Col, hanging from the top edge like the camera housing of a MacBook.
    case notch
    /// A larger capsule below the menu bar.
    case below
}

/// Every size the island takes on one screen. The canvas is the largest area it ever covers, open, with room for
/// its shadow; the window only grows to it while the island is open.
public struct IslandLayout: Equatable, Sendable {
    public let notch: NotchMetrics

    public let size: IslandSize
    /// How the island looks where there is no notch. Under a real one, only `.below` changes anything: the island
    /// then floats below the menu bar instead of hanging from the notch.
    public let floating: FloatingStyle
    /// Free room beside the resting island on its tighter side, up to the nearest menu or icon, margin taken; nil when
    /// unknown. The swell under the pointer stays inside it.
    public var sideRoom: CGFloat?
    /// The app's menus reach the middle of the menu bar: a floating island waits right below them, as a slim handle.
    public var isCrowded = false
    /// Widest a wing of the compact island may ever grow, whatever the setting: the canvas makes room for it.
    public static let maximumWing: CGFloat = 160
    /// Widest a wing grows by default, so a long title never swallows the menu bar.
    public static let standardWing: CGFloat = 100
    /// The narrow and wide widths offered in Settings, Appearance.
    public static let narrowWing: CGFloat = 64
    public static let wideWing: CGFloat = 140
    /// Widest a wing may grow on this screen, as the user chose (Settings, Appearance), up to `maximumWing`.
    public let wingLimit: CGFloat
    static let shadowMargin: CGFloat = 40

    /// Without a style, a real notch is hung from and a screen without one gets the capsule below its menu bar.
    public init(notch: NotchMetrics, size: IslandSize = .standard, floating: FloatingStyle? = nil, sideRoom: CGFloat? = nil,
                wingLimit: CGFloat = IslandLayout.standardWing) {
        self.notch = notch
        self.wingLimit = min(max(wingLimit, WingBudget.minimum), Self.maximumWing)
        self.size = size
        self.floating = floating ?? (notch.isHardware ? .notch : .below)
        self.sideRoom = sideRoom
    }

    /// The style in effect, nil for an island hanging from a real notch. Around a camera in a hole of the screen there is
    /// nothing to hang from: the island is a capsule on the camera's line, or sits below the menu bar.
    public var style: FloatingStyle? {
        if notch.isHardware {
            if floating == .below { return .below }
            return notch.hole == nil ? nil : .pill
        }
        return floating
    }

    /// The island is a capsule around a camera in a hole of the screen.
    public var circlesCamera: Bool { notch.hole != nil && style == .pill }

    /// The island floats, with no camera to go around: both its items sit at its two ends, and it stays centred.
    public var floats: Bool { style == .island }

    /// Height of the open island's first row: the camera's, or on a floating island one its round corners leave room in.
    public var rowHeight: CGFloat {
        if floats { return max(notch.height, Self.cardRow) }
        return circlesCamera ? pillHeight : notch.height
    }

    /// Height of the row the closed island's items are sized for.
    public var itemRow: CGFloat { floats ? islandHeight + 2 : rowHeight }

    /// Width of the camera the open island's first row keeps clear; none on a floating island.
    public var cameraWidth: CGFloat { floats ? 0 : notch.width }

    /// Width of the island with nothing to show.
    public var bareWidth: CGFloat {
        if floats { return (restHeight * Self.restProportion).rounded() }
        return circlesCamera ? notch.hole?.width ?? notch.width : notch.width
    }

    /// The island sits in the menu bar row, where menus and icons around it must stay clear: under a real notch, as a
    /// drawn notch, or as a pill.
    public var sharesMenuBar: Bool { style != .below }

    /// An activity with no room beside the camera can go beneath it: in a strip of the island that hangs from the top
    /// edge, as a real or a drawn notch, or in a small capsule of its own under a camera in a hole.
    public var canHangBeneath: Bool { style == nil || style == .notch || circlesCamera || floats }

    /// Height of the strip beneath the camera, its items' height, and how far they keep from its rounded corners.
    public static let beneathHeight: CGFloat = 22
    public static let beneathItem: CGFloat = 15
    public static let beneathInset: CGFloat = 13
    /// Distance from the menu bar down to the strip when it floats on its own.
    static let beneathDrop: CGFloat = 4
    /// Room between the two items of the strip.
    public static let beneathGap: CGFloat = 8
    /// Widest the two items of the strip may be together, the gap between them included.
    public var beneathRoom: CGFloat { max(0, notch.width - Self.beneathInset * 2) }

    /// How far the island reaches past its wings on each side, at most: its ears, and its swell under the pointer.
    /// Wings leave this much of their room free.
    public var wingOverhang: CGFloat {
        style == .pill ? Self.peekSwellWithWings / 2 : Self.wingEar + Self.peekSwellWithWings / 2
    }

    /// Radius of the ears of the island with an activity, and of the bare island under the pointer.
    static let wingEar: CGFloat = 5
    static let ear: CGFloat = 6
    /// How much wider the island grows under the pointer. With an activity its wings already fill the room they were
    /// given, so it only grows taller; bare, it also grows wider.
    static let peekSwellWithWings: CGFloat = 0
    /// How much taller it grows under the pointer: a nudge, not a step towards opening.
    static let peekRise: CGFloat = 3
    static let peekSwell: CGFloat = 14

    /// The outline for a state. `wings` widens the island on both sides of the camera to show a live activity.
    public func shape(for state: IslandState, wings: Wings = .none) -> IslandShape {
        var shape = attachedShape(for: state, wings: wings)
        switch style {
        case nil, .notch?:
            return shape
        case .island?:
            return floatingShape(for: state, wings: wings)
        case .below?:
            // Below the menu bar the island floats, a capsule when closed.
            shape.gap = notch.height + Self.floatingGap
            shape.earRadius = 0
            if state != .expanded {
                shape.height = Self.floatingHeight + (state == .peek ? 4 : 0)
                shape.cornerRadius = shape.height / 2
            }
        case .pill?:
            // In the menu bar, clear of the top edge: a capsule closed, a card with four round corners open.
            shape.earRadius = 0
            shape.gap = pillInset
            if wings.beneath, state != .expanded, canHangBeneath {
                // Under the camera's line, below the menu bar: macOS's island and the menus keep theirs.
                shape.gap = notch.height + Self.beneathDrop
                shape.height = Self.beneathHeight + 4 + (state == .peek ? 4 : 0)
                shape.cornerRadius = shape.height / 2
                return shape
            }
            switch state {
            case .collapsed:
                shape.height = pillHeight
            case .peek:
                shape.height = pillHeight + 2
                shape.gap = pillInset - 1
            case .expanded:
                shape.cornerRadius = 30
            }
            if state != .expanded { shape.cornerRadius = shape.height / 2 }
        }
        return shape
    }

    /// Height of the floating capsule, and its distance below the menu bar.
    static let floatingHeight: CGFloat = 34
    static let floatingGap: CGFloat = 6

    // MARK: The floating island

    /// The iPhone's island is this many times as wide as it is tall.
    static let restProportion: CGFloat = 3.4
    /// Distance from the top edge down to the open island: clear of it, like a card held in front of the desktop.
    static let cardGap: CGFloat = 8
    static let cardRow: CGFloat = 36
    static let cardCorner: CGFloat = 32
    /// The handle left below the menu bar while menus have the island's place.
    static let handle = CGSize(width: 40, height: 5)
    static let handleGap: CGFloat = 3
    /// How much taller it grows under the pointer.
    static let islandRise: CGFloat = 4
    /// Around the closed island, for the shadow it floats on.
    static let restMargin: CGFloat = 14

    /// At rest it sits inside the menu bar, its margins even above and below.
    var restHeight: CGFloat { max(20, notch.height - 6) }
    var restGap: CGFloat { max(2, (notch.height - restHeight) / 2) }
    /// With an activity it comes forward, a little past the menu bar, so a cover or an icon can be told at a glance on
    /// a small screen too.
    var islandHeight: CGFloat { max(restHeight, min(max(notch.height + 2, 28), 34)) }

    private func floatingShape(for state: IslandState, wings: Wings) -> IslandShape {
        let wings = wings.clamped(to: wingLimit)
        func capsule(_ width: CGFloat, _ height: CGFloat, gap: CGFloat) -> IslandShape {
            IslandShape(width: width, height: height, earRadius: 0, cornerRadius: height / 2, gap: gap)
        }
        if state == .expanded {
            return IslandShape(width: size.open.width, height: rowHeight + size.open.content, earRadius: 0, cornerRadius: Self.cardCorner, gap: Self.cardGap)
        }
        let below = notch.height + Self.floatingGap
        let peek = state == .peek
        if wings.isEmpty {
            if isCrowded {
                return peek ? capsule(bareWidth, restHeight + Self.islandRise, gap: below)
                    : capsule(Self.handle.width, Self.handle.height, gap: notch.height + Self.handleGap)
            }
            return capsule(bareWidth + (peek ? peekSwell(wings) : 0), restHeight + (peek ? Self.islandRise : 0), gap: restGap)
        }
        let span = wings.leading + wings.trailing
        // A single item sits in the middle: there is nothing to keep it to one side of.
        let width = wings.leading > 0 && wings.trailing > 0 ? notch.width + span : max(bareWidth, span + notch.width / 2)
        return capsule(width + (peek && wings.beneath ? 8 : 0), islandHeight + (peek ? Self.islandRise : 0), gap: wings.beneath ? below : restGap)
    }

    /// Distance between the pill and the top edge, and its height: centred in the menu bar.
    var pillInset: CGFloat { notch.hole?.inset ?? max(2, min(3, (notch.height - 16) / 2)) }
    var pillHeight: CGFloat { notch.height - pillInset * 2 }

    private func attachedShape(for state: IslandState, wings: Wings) -> IslandShape {
        let wings = wings.clamped(to: wingLimit)
        if wings.beneath, state != .expanded, canHangBeneath {
            // As wide as the camera, a little taller: the island grows down, never over the menu bar.
            let peek = state == .peek
            return IslandShape(
                width: notch.width,
                height: notch.height + Self.beneathHeight + (peek ? 4 : 0),
                earRadius: Self.wingEar,
                cornerRadius: peek ? 14 : 12
            )
        }
        let span = wings.leading + wings.trailing
        let offset = (wings.trailing - wings.leading) / 2
        let middle = wings.isEmpty ? bareWidth : notch.width
        switch state {
        case .collapsed:
            return IslandShape(
                width: middle + span,
                height: notch.height,
                earRadius: wings.isEmpty ? 4 : Self.wingEar,
                cornerRadius: wings.isEmpty ? 9 : 12,
                offset: offset
            )
        case .peek:
            return IslandShape(
                width: middle + span + peekSwell(wings), height: notch.height + Self.peekRise,
                earRadius: wings.isEmpty ? Self.ear : Self.wingEar, cornerRadius: 13, offset: offset
            )
        case .expanded:
            return IslandShape(
                width: max(size.open.width, notch.width + 160),
                height: rowHeight + size.open.content,
                earRadius: 14,
                cornerRadius: 34
            )
        }
    }

    /// How much wider the island grows under the pointer. Bare, it swells as far as the menu bar lets it, and only
    /// grows taller when a menu sits right against it.
    private func peekSwell(_ wings: Wings) -> CGFloat {
        guard wings.isEmpty else { return Self.peekSwellWithWings }
        guard let sideRoom else { return Self.peekSwell }
        // Around a hole the room is measured from what the island keeps clear, and the bare island is well inside it.
        if circlesCamera { return sideRoom > 0 ? Self.peekSwell : 0 }
        // The room is measured from the middle its items keep clear, and the floating island at rest is wider than it.
        if floats { return min(Self.peekSwell, max(0, sideRoom * 2 - (bareWidth - notch.width))).rounded(.down) }
        let ear = style == .pill ? 0 : Self.ear
        return min(Self.peekSwell, max(0, (sideRoom - ear) * 2)).rounded(.down)
    }

    /// Size of the window for a state. Collapsed and peeking, it hugs the shape so the menu bar around the notch
    /// keeps receiving clicks; open, it leaves room for the shadow.
    /// The window stays centred on the notch, so a shape pulled to one side widens it on both.
    public func windowSize(for state: IslandState, wings: Wings = .none) -> CGSize {
        let shape = shape(for: state, wings: wings)
        guard state == .expanded else {
            let margin = floats ? Self.restMargin : 0
            return CGSize(width: shape.outerWidth + (abs(shape.offset) + margin) * 2, height: shape.gap + shape.height + margin)
        }
        return CGSize(width: shape.outerWidth + Self.shadowMargin * 2, height: shape.gap + shape.height + Self.shadowMargin)
    }

    public var canvasSize: CGSize {
        let open = windowSize(for: .expanded)
        let widest = notch.width + Self.maximumWing * 2 + Self.peekSwell + Self.ear * 2
        return CGSize(width: max(open.width, widest), height: open.height)
    }

    /// Where a wing's item sits, centred in the wing beside the camera, top-left origin.
    public func wingCenter(leading: Bool, wings: Wings) -> CGPoint {
        let wings = wings.clamped(to: wingLimit)
        if floats {
            let closed = shape(for: .collapsed, wings: wings)
            let both = wings.leading > 0 && wings.trailing > 0
            let x = both ? (closed.width - (leading ? wings.leading : wings.trailing)) / 2 : 0
            return CGPoint(x: canvasSize.width / 2 + (leading ? -x : x), y: closed.gap + closed.height / 2)
        }
        if wings.beneath, canHangBeneath {
            // The items of the strip sit against its two ends, below the camera.
            let collapsed = shape(for: .collapsed, wings: wings)
            let half = notch.width / 2 - Self.beneathInset
            let x = leading ? -half + wings.leading / 2 : half - wings.trailing / 2
            let y = circlesCamera ? collapsed.gap + collapsed.height / 2 : collapsed.gap + notch.height + Self.beneathHeight / 2
            return CGPoint(x: canvasSize.width / 2 + x, y: y)
        }
        let offset = notch.width / 2 + (leading ? wings.leading : wings.trailing) / 2
        let collapsed = shape(for: .collapsed, wings: wings)
        return CGPoint(x: canvasSize.width / 2 + (leading ? -offset : offset), y: collapsed.gap + collapsed.height / 2)
    }

    /// The open island's body in the canvas, top-left origin: the content lays itself out in it, leaving the camera
    /// alone in the top row.
    public var contentFrame: CGRect {
        let open = shape(for: .expanded)
        return CGRect(x: (canvasSize.width - open.width) / 2, y: open.gap, width: open.width, height: open.height)
    }

    /// Where the pointer is on the island, top-left origin: the shape, and for a capsule in the menu bar the few points
    /// above it too, so a pointer pushed against the top edge of the screen still finds it.
    public func hoverFrame(for state: IslandState, wings: Wings = .none) -> CGRect {
        let frame = frame(for: state, wings: wings)
        // Below the menu bar, a slim handle takes a few points more than it shows.
        if floats, frame.minY >= notch.height { return frame.insetBy(dx: -4, dy: -3) }
        guard style == .pill || floats, frame.minY < notch.height else { return frame }
        return CGRect(x: frame.minX, y: 0, width: frame.width, height: frame.maxY)
    }

    /// Bounding box of the shape for a state in the canvas, top-left origin.
    public func frame(for state: IslandState, wings: Wings = .none) -> CGRect {
        let shape = shape(for: state, wings: wings)
        return CGRect(x: (canvasSize.width - shape.outerWidth) / 2 + shape.offset, y: shape.gap, width: shape.outerWidth, height: shape.height)
    }
}

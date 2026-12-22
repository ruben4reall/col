import Foundation

/// What a page of the open island can hold.
public enum WidgetKind: String, Codable, CaseIterable, Sendable {
    case music, lyrics, clock, agenda, prompter, ai, shelf, clipboard, tools, system
    case weather, devices, pomodoro
    /// Widgets pushed by other programs and devices, or read from an address (docs/widgets.md).
    case widgets
    /// The menu bar's drawers and their icons (3.2).
    case menuBar
    /// The Mac's battery: its last day, the charge limit, its health (3.3).
    case battery

    /// The widths the widget can be drawn at: half a page beside another widget, or the whole page.
    public var widths: Set<WidgetWidth> {
        switch self {
        case .music, .lyrics, .agenda, .prompter, .ai, .weather, .devices, .pomodoro, .widgets, .battery: [.half, .full]
        case .clock: [.half]
        case .shelf, .clipboard, .tools, .system, .menuBar: [.full]
        }
    }

    /// False for a widget that has nothing to show at times (the player while nothing plays, lyrics a track has not,
    /// devices while no accessory reports a battery, widgets while none was pushed or set up, the battery on a Mac
    /// without one): another widget of the same place stands in for it.
    public var alwaysShows: Bool { ![.music, .lyrics, .devices, .widgets, .battery].contains(self) }
}

public enum WidgetWidth: String, Codable, Sendable {
    case half, full
}

/// One place on a page: widgets in order of preference. The island shows the first one that has something to show,
/// and the last one when none has: the player while music plays, and the clock otherwise.
public struct WidgetStack: Codable, Equatable, Hashable, Sendable {
    public var widgets: [WidgetKind]

    public init(_ widgets: [WidgetKind]) {
        self.widgets = widgets
    }

    /// The widget on show, given which widgets have something to show.
    public func shown(where available: (WidgetKind) -> Bool) -> WidgetKind? {
        widgets.first(where: available) ?? widgets.last
    }
}

/// A page of the open island: one stack across the whole page, or two side by side.
public struct PageLayout: Codable, Equatable, Hashable, Sendable, Identifiable {
    public var id: String
    /// A name given by the user; nil shows a name made from the page's content.
    public var name: String?
    /// The SF Symbol of the page's tab; nil takes the first widget's.
    public var symbol: String?
    public var stacks: [WidgetStack]

    public init(id: String, name: String? = nil, symbol: String? = nil, stacks: [WidgetStack]) {
        self.id = id
        self.name = name
        self.symbol = symbol
        self.stacks = stacks
    }

    /// Each widget's width on this page.
    public var width: WidgetWidth { stacks.count == 1 ? .full : .half }

    /// Every widget on the page, in reading order.
    public var widgets: [WidgetKind] { stacks.flatMap(\.widgets) }

    /// Two stacks become one wide one, or one becomes two, keeping every widget that can live at the new width.
    public mutating func setColumns(_ count: Int) {
        guard (1...2).contains(count), count != stacks.count else { return }
        if count == 1 {
            var merged: [WidgetKind] = []
            for kind in widgets where kind.widths.contains(.full) && !merged.contains(kind) { merged.append(kind) }
            stacks = [WidgetStack(merged.isEmpty ? [.agenda] : merged)]
        } else {
            let half = widgets.filter { $0.widths.contains(.half) }
            let first = half.first ?? .clock
            let second = half.dropFirst().first ?? (first == .clock ? .agenda : .clock)
            stacks = [WidgetStack([first]), WidgetStack([second])]
        }
    }
}

/// The user's pages, in tab order.
public struct PageDeck: Codable, Equatable, Sendable {
    public var pages: [PageLayout]

    public init(pages: [PageLayout]) {
        self.pages = pages
    }

    public static let homeID = "home"

    /// The pages Col starts with: the player with its lyrics beside it (the clock and the agenda while nothing plays),
    /// the prompter, then the tools.
    public static let standard = PageDeck(pages: [
        PageLayout(id: homeID, symbol: "house.fill", stacks: [WidgetStack([.music, .clock]), WidgetStack([.lyrics, .agenda])]),
        PageLayout(id: "prompter", stacks: [WidgetStack([.prompter])]),
        PageLayout(id: "shelf", stacks: [WidgetStack([.shelf])]),
        PageLayout(id: "clipboard", stacks: [WidgetStack([.clipboard])]),
        PageLayout(id: "tools", stacks: [WidgetStack([.tools])]),
        PageLayout(id: "system", stacks: [WidgetStack([.system])]),
    ])

    /// The battery's page, second after Home on a Mac with a battery (3.3).
    public static let batteryPage = PageLayout(id: "battery", symbol: "battery.75percent", stacks: [WidgetStack([.battery])])

    /// The deck with the battery's page right after the first one, unless a page already holds the battery.
    public func addingBatteryPage() -> PageDeck {
        guard firstPage(holding: .battery) == nil else { return self }
        var deck = self
        var page = Self.batteryPage
        while deck.pages.contains(where: { $0.id == page.id }) { page.id += "-1" }
        deck.pages.insert(page, at: min(1, deck.pages.count))
        return deck
    }

    /// The page of the menu bar's drawers, added when the drawers are turned on.
    public static let menuBarPage = PageLayout(id: "menubar", symbol: "menubar.rectangle", stacks: [WidgetStack([.menuBar])])

    /// The deck with the drawers' page after the others, unless a page already holds them.
    public func addingMenuBarPage() -> PageDeck {
        guard firstPage(holding: .menuBar) == nil else { return self }
        var deck = self
        var page = Self.menuBarPage
        while deck.pages.contains(where: { $0.id == page.id }) { page.id += "-1" }
        deck.pages.append(page)
        return deck
    }

    /// The optional pages Islet 1 showed until its list was saved.
    static let isletPages = ["shelf", "clipboard", "tools", "system"]

    /// The pages of someone coming from Islet 1, which kept a list of the optional pages turned on, in order (nil when
    /// it never saved one). Home comes first, then the two pages 2.0 brings, the prompter and the AI apps, then Islet's
    /// own pages as they were.
    public static func migrating(enabledPages: [String]?) -> PageDeck {
        let optional: [String: WidgetKind] = ["prompter": .prompter, "ai": .ai, "shelf": .shelf, "clipboard": .clipboard, "tools": .tools, "system": .system]
        var pages = [standard.pages[0]]
        for key in ["prompter", "ai"] + (enabledPages ?? isletPages) {
            guard let kind = optional[key], !pages.contains(where: { $0.id == key }) else { continue }
            pages.append(PageLayout(id: key, stacks: [WidgetStack([kind])]))
        }
        return PageDeck(pages: pages)
    }

    /// The deck with everything a page cannot hold taken out: widgets too wide or too narrow for their place,
    /// repeated widgets, empty places and pages, repeated ids. A deck always keeps at least one page.
    public func validated() -> PageDeck {
        var seenIDs: Set<String> = []
        var pages: [PageLayout] = []
        for var page in self.pages {
            guard !page.id.isEmpty, !seenIDs.contains(page.id) else { continue }
            if page.stacks.count > 2 { page.stacks = Array(page.stacks.prefix(2)) }
            // A place that empties can widen the other one, which may then lose widgets too: repeat until it holds.
            var previous: [WidgetStack] = []
            while previous != page.stacks {
                previous = page.stacks
                let width = page.width
                page.stacks = page.stacks.map { stack in
                    var kept: [WidgetKind] = []
                    for kind in stack.widgets where kind.widths.contains(width) && !kept.contains(kind) { kept.append(kind) }
                    return WidgetStack(kept)
                }.filter { !$0.widgets.isEmpty }
            }
            guard !page.stacks.isEmpty else { continue }
            seenIDs.insert(page.id)
            pages.append(page)
        }
        return PageDeck(pages: pages.isEmpty ? [Self.standard.pages[0]] : pages)
    }

    public func page(_ id: String) -> PageLayout? {
        pages.first { $0.id == id }
    }

    /// The first page that holds a widget, to go to it: the shelf when files are dropped on the notch.
    public func firstPage(holding kind: WidgetKind) -> PageLayout? {
        pages.first { $0.widgets.contains(kind) }
    }

    public mutating func move(_ id: String, by offset: Int) {
        guard let index = pages.firstIndex(where: { $0.id == id }) else { return }
        let target = min(max(index + offset, 0), pages.count - 1)
        guard target != index else { return }
        let page = pages.remove(at: index)
        pages.insert(page, at: target)
    }

    /// Removes a page, unless it is the last one.
    public mutating func remove(_ id: String) {
        guard pages.count > 1 else { return }
        pages.removeAll { $0.id == id }
    }

    /// Adds a page after the others and returns it.
    @discardableResult
    public mutating func add(_ stacks: [WidgetStack], id: String = UUID().uuidString) -> PageLayout {
        let page = PageLayout(id: id, stacks: stacks)
        pages.append(page)
        return page
    }

    public mutating func update(_ page: PageLayout) {
        guard let index = pages.firstIndex(where: { $0.id == page.id }) else { return }
        pages[index] = page
    }
}

/// How the open island's top row shares the room on each side of the camera between the page tabs and the buttons
/// that follow them (Live, Settings): every page keeps its icon, as on the iPhone's tab bar, rather than becoming a dot.
public enum TabRow {
    public struct Plan: Equatable, Sendable {
        /// Tabs on the left of the camera; the rest continue on its right, before the buttons.
        public let left: Int
        public let right: Int
        /// Width of each tab and button.
        public let cell: CGFloat
    }

    /// The width a tab gets when there is room: an icon of 12.5 points and a comfortable target.
    public static let roomyCell: CGFloat = 24
    /// Narrowest a tab may be and still be easy to hit; below it, the page menu takes over.
    public static let tightestCell: CGFloat = 18

    /// Pages fill the left side first, then the right, where the buttons always end the row. The widest cell that lets
    /// everything fit, or nil when even the tightest does not.
    public static func plan(pages: Int, buttons: Int, room: CGFloat) -> Plan? {
        guard pages > 0, room > 0 else { return nil }
        // The fuller side holds at least half of everything, and at least the buttons.
        let fuller = max((pages + buttons + 1) / 2, buttons)
        let cell = min(roomyCell, room / CGFloat(fuller))
        guard cell >= tightestCell else { return nil }
        let perSide = Int((room / cell + 0.001).rounded(.down))
        let left = min(pages, perSide)
        return Plan(left: left, right: pages - left, cell: cell)
    }

    /// Without a camera to go around, everything shares one run: the pages on the left, the buttons at its other end.
    public static func plan(pages: Int, buttons: Int, span: CGFloat) -> Plan? {
        guard pages > 0, span > 0 else { return nil }
        let cell = min(roomyCell, span / CGFloat(pages + buttons))
        return cell >= tightestCell ? Plan(left: pages, right: 0, cell: cell) : nil
    }

    /// The icon's size in a cell: 12.5 points from a cell of 22, a little smaller in a tighter one.
    public static func iconSize(in cell: CGFloat) -> CGFloat {
        min(12.5, max(11, 12.5 * cell / 22))
    }
}

/// What a key does in the open island once it has the keyboard (after a click in it, or the shortcut that opened it).
public enum IslandKey: Equatable, Sendable {
    case previousPage, nextPage, close, settings
    /// ⌘1 to ⌘9: the page at this place in the deck, from 0.
    case page(Int)

    /// The key's meaning, or nil for keys the island leaves alone. `command` and `otherModifiers` say which modifier
    /// keys are down; the arrows' own flags (function, numeric pad) are not modifiers here.
    public static func action(keyCode: UInt16, characters: String?, command: Bool, otherModifiers: Bool) -> IslandKey? {
        guard !otherModifiers else { return nil }
        if !command {
            switch keyCode {
            case 123: return .previousPage
            case 124: return .nextPage
            case 53: return .close
            default: return nil
            }
        }
        guard let characters else { return nil }
        if characters == "," { return .settings }
        if let number = Int(characters), (1...9).contains(number) { return .page(number - 1) }
        return nil
    }
}

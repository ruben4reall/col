import AppKit
import ColCore
import Observation
import SwiftUI

/// Battery, Wi-Fi, volume and more in a single icon of the menu bar. Under the pointer it unfolds into one icon per
/// reading; a click opens its panel. Off, it has no icon, reads nothing and runs nothing.
@MainActor
@Observable
final class OneIcon: NSObject {
    static let shared = OneIcon()

    let readings = MacReadings()
    private(set) var setup = OneIconSetup()

    @ObservationIgnored private weak var system: SystemActivities?
    @ObservationIgnored private let macIcons = ReplacedIcons()
    @ObservationIgnored private var item: NSStatusItem?
    @ObservationIgnored private var pointer: OneIconPointer?
    @ObservationIgnored private var panel: OneIconPanelController?

    /// 0 folded, 1 unfolded.
    @ObservationIgnored private var unfolding: CGFloat = 0
    @ObservationIgnored private var isUnfolded = false
    @ObservationIgnored private var highlighted: MacReading?
    @ObservationIgnored private var face = OneIconFace()
    @ObservationIgnored private var segments: [OneIconSegment] = []
    @ObservationIgnored private var former: OneIconFace?
    @ObservationIgnored private var crossing: CGFloat = 1
    @ObservationIgnored private var moment: (reading: MacReading, symbol: String?)?
    @ObservationIgnored private var momentEnd: Task<Void, Never>?
    @ObservationIgnored private var hover: Task<Void, Never>?
    @ObservationIgnored private var animation: Timer?
    /// When the last frame was drawn: the animation follows the clock, not the count of frames, so a busy moment
    /// cannot slow it down.
    @ObservationIgnored private var lastFrame: CFTimeInterval = 0
    /// The readings an unfolding needs, started once it has unfolded: their first reading would cost it frames.
    @ObservationIgnored private var readersPending = false
    @ObservationIgnored private var drawn: [MacReading: ReadingValue] = [:]
    @ObservationIgnored private var lastOutput: UInt32?
    /// Nothing is a moment while the icon is settling in.
    @ObservationIgnored private var quietUntil = Date.distantPast

    static let autosaveName = "col.icon"
    private static let positionKey = "NSStatusItem Preferred Position \(autosaveName)"

    /// The settings show the icon, unfolded too, and the profiles: their readings are needed while they do.
    var isPreviewed = false {
        didSet { if item != nil { readings.need(needed, watched: isUnfolded || panel != nil) } }
    }

    /// The icon's place, in AppKit coordinates, for the island: before macOS 27 Col says itself where its items are.
    var itemFrame: CGRect? { item?.button?.window?.frame }

    // MARK: On and off

    func connect(_ system: SystemActivities) {
        self.system = system
        update()
    }

    /// Follows the settings.
    func update() {
        guard let system, Preferences.oneIconEnabled else { return stop() }
        let former = setup
        setup = Preferences.oneIconSetup
        if item == nil {
            readings.onChange = { [weak self] in self?.readingsChanged() }
            readings.bluetooth.onArrival = { [weak self] device in self?.arrived(device) }
            readings.start(system: system)
            quietUntil = Date().addingTimeInterval(3)
            makeItem()
        }
        pointer?.isActive = Preferences.oneIconUnfolds && !setup.unfolded.isEmpty
        macIcons.replace(Preferences.oneIconReplaces && ReplacedIcons.isOffered ? shown : [])
        if pointer?.isActive == false, panel == nil { fold(immediately: true) }
        readings.need(needed, watched: isUnfolded || panel != nil)
        redraw(crossing: former != setup)
    }

    func stop() {
        macIcons.replace([])
        guard item != nil else { return }
        closePanel()
        hover?.cancel()
        momentEnd?.cancel()
        moment = nil
        animation?.invalidate()
        animation = nil
        isUnfolded = false
        readersPending = false
        unfolding = 0
        readings.stop()
        if let item {
            // Taking an item away makes macOS forget where the person had put it.
            let key = Self.positionKey, place = UserDefaults.standard.object(forKey: key)
            NSStatusBar.system.removeStatusItem(item)
            if let place { UserDefaults.standard.set(place, forKey: key) }
        }
        item = nil
        pointer = nil
    }

    /// What the icon shows without its panel, folded or unfolded.
    private var shown: Set<MacReading> {
        Preferences.oneIconUnfolds ? setup.inTheMark.union(setup.unfolded) : setup.inTheMark
    }

    private var needed: Set<MacReading> {
        var needed = setup.inTheMark
        if isUnfolded { needed.formUnion(setup.unfolded) }
        if isPreviewed { needed.formUnion(setup.unfolded + OneIconProfile.builtIn.flatMap(\.setup.inTheMark)) }
        if panel != nil { needed.formUnion(MacReading.allCases.filter(Preferences.oneIconPanelShows)) }
        return needed
    }

    private func makeItem() {
        let key = Self.positionKey
        // The first time, at the right end, beside Control Centre: at the left end, where macOS puts a new icon, a full
        // menu bar would hide it at once. One point and not zero, which macOS 27 reads as no place at all. After that
        // macOS remembers where the person drags it.
        if UserDefaults.standard.double(forKey: key) <= 0 { UserDefaults.standard.set(1.0, forKey: key) }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.autosaveName = Self.autosaveName
        item.behavior = []
        if let button = item.button {
            button.target = self
            button.action = #selector(clicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.imagePosition = .imageOnly
            let pointer = OneIconPointer(frame: button.bounds)
            pointer.autoresizingMask = [.width, .height]
            pointer.onMove = { [weak self] in self?.pointerMoved() }
            pointer.onExit = { [weak self] in self?.pointerLeft() }
            button.addSubview(pointer)
            self.pointer = pointer
        }
        self.item = item
    }

    // MARK: Drawing

    private func readingsChanged() {
        noticeMoments()
        redraw(crossing: false)
    }

    /// Draws again when what is drawn would differ, and only then: most samples change nothing that shows.
    private func redraw(crossing: Bool) {
        guard item != nil else { return }
        let face = moment.map { OneIconComposer.moment($0.reading, symbol: $0.symbol, setup: setup, readings: readings) }
            ?? OneIconComposer.face(setup, readings: readings)
        let segments = fitting(OneIconComposer.segments(setup.unfolded, from: readings))
        guard face != self.face || segments != self.segments || item?.button?.image == nil else { return }
        if crossing, unfolding == 0, !reducesMotion {
            former = self.face
            self.crossing = 0
        }
        self.face = face
        self.segments = segments
        paint()
        if self.crossing < 1 { animate() }
    }

    private func paint() {
        guard let button = item?.button else { return }
        let side = CGFloat(Preferences.oneIconSize.side)
        button.image = unfolding > 0
            ? OneIconDrawing.unfolded(segments, face: face, side: side, progress: unfolding, highlighted: highlighted)
            : OneIconDrawing.folded(face, side: side, former: former, progress: crossing)
        let words = OneIconComposer.words(setup, readings: readings)
        if button.accessibilityLabel() != words { button.setAccessibilityLabel(words) }
        button.toolTip = pointer?.isActive == true ? nil : words
    }

    /// The readings that fit between the notch and the icon's place: past it macOS would hide icons, this one perhaps.
    private func fitting(_ segments: [OneIconSegment]) -> [OneIconSegment] {
        guard let screen = item?.button?.window?.screen ?? NSScreen.main else { return segments }
        let room = (screen.auxiliaryTopRightArea?.width ?? screen.frame.width / 2) * 0.6
        var kept = segments
        while kept.count > 1, (OneIconDrawing.frames(of: kept, side: 20).last?.frame.maxX ?? 0) > room { kept.removeFirst() }
        return kept
    }

    private var reducesMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    /// How long the pointer rests before the icon unfolds: enough to let one on its way elsewhere pass.
    static let hoverDelay: Duration = .milliseconds(60)
    /// How long the pointer is away before the icon folds again.
    static let foldDelay: Duration = .milliseconds(260)
    static let unfoldDuration: CFTimeInterval = 0.22
    static let foldDuration: CFTimeInterval = 0.16
    static let crossingDuration: CFTimeInterval = 0.2

    /// Moves the fold and the crossing on, at the screen's own pace (120 times a second on ProMotion), for the fifth
    /// of a second they take.
    private func animate() {
        guard animation == nil else { return }
        let fps = Double(item?.button?.window?.screen?.maximumFramesPerSecond ?? NSScreen.main?.maximumFramesPerSecond ?? 60)
        lastFrame = CACurrentMediaTime()
        let timer = Timer(timeInterval: 1 / max(60, min(fps, 120)), repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.step() } }
        RunLoop.main.add(timer, forMode: .common)
        animation = timer
    }

    private var foldTarget: CGFloat { isUnfolded ? 1 : 0 }

    private func step() {
        let now = CACurrentMediaTime()
        // A long stall moves it on by a frame or so, never all the way at once.
        let elapsed = min(max(now - lastFrame, 0), 1 / 30)
        lastFrame = now
        let change = CGFloat(elapsed / (isUnfolded ? Self.unfoldDuration : Self.foldDuration))
        unfolding = isUnfolded ? min(1, unfolding + change) : max(0, unfolding - change)
        if crossing < 1 {
            crossing = min(1, crossing + CGFloat(elapsed / Self.crossingDuration))
            if crossing == 1 { former = nil }
        }
        paint()
        guard unfolding == foldTarget, crossing == 1 else { return }
        animation?.invalidate()
        animation = nil
        startPendingReaders()
        // The readings came to the pointer, which may not move again.
        if isUnfolded, panel == nil { highlight() }
    }

    /// Starts what the unfolded icon reads, once it stands still.
    private func startPendingReaders() {
        guard readersPending else { return }
        readersPending = false
        readings.need(needed, watched: isUnfolded || panel != nil)
    }

    // MARK: Unfolding

    private func pointerMoved() {
        hover?.cancel()
        hover = nil
        if isUnfolded {
            highlight()
            return
        }
        guard NSEvent.pressedMouseButtons == 0 else { return }
        // A pointer on its way to another icon does not stop here.
        hover = Task { [weak self] in
            try? await Task.sleep(for: Self.hoverDelay)
            guard !Task.isCancelled else { return }
            self?.unfold()
        }
    }

    private func pointerLeft() {
        hover?.cancel()
        guard isUnfolded, panel == nil else { return }
        if highlighted != nil {
            highlighted = nil
            paint()
        }
        hover = Task { [weak self] in
            try? await Task.sleep(for: Self.foldDelay)
            guard !Task.isCancelled else { return }
            self?.fold(immediately: self?.reducesMotion == true)
        }
    }

    private func unfold() {
        guard item != nil, !isUnfolded, pointer?.isActive == true else { return }
        isUnfolded = true
        segments = fitting(OneIconComposer.segments(setup.unfolded, from: readings))
        if reducesMotion {
            unfolding = 1
            paint()
            readings.need(needed, watched: true)
            highlight()
        } else {
            // The readings shown unfolded keep their last values meanwhile.
            readersPending = true
            animate()
        }
    }

    private func fold(immediately: Bool) {
        guard isUnfolded else { return }
        isUnfolded = false
        highlighted = nil
        readersPending = false
        readings.need(needed, watched: panel != nil)
        if immediately {
            unfolding = 0
            paint()
        } else {
            animate()
        }
    }

    private func highlight() {
        let reading = readingUnderPointer
        guard reading != highlighted else { return }
        highlighted = reading
        paint()
    }

    /// The reading under the pointer; nil while the icon is folded, or when the pointer is elsewhere (a click from
    /// VoiceOver). Asked of the pointer itself: macOS 27 draws the menu bar in its own process, and the events it passes
    /// on give the middle of the icon for a click and an old place while the icon widens.
    private var readingUnderPointer: MacReading? {
        guard isUnfolded, let button = item?.button, let image = button.image, let window = button.window else { return nil }
        let frame = window.convertToScreen(button.convert(button.bounds, to: nil))
        let pointer = NSEvent.mouseLocation
        guard frame.minX...frame.maxX ~= pointer.x, pointer.y >= frame.minY - 2 else { return nil }
        let origin = frame.midX - image.size.width / 2
        return OneIconDrawing.reading(at: pointer.x - origin, of: segments, side: CGFloat(Preferences.oneIconSize.side))
    }

    // MARK: Moments

    /// Compares what the readings say with what they said: a charger plugged in, a volume turned, an output changed.
    private func noticeMoments() {
        let before = drawn
        drawn = readings.values
        let output = readings.outputID
        defer { lastOutput = output }
        guard Preferences.oneIconMoments, Date() >= quietUntil else { return }
        if let old = before[.battery], let new = drawn[.battery], old.isPlugged != new.isPlugged {
            show(.battery, symbol: nil)
        } else if output != lastOutput, lastOutput != nil, let system, let device = system.audio.output, device.transport != .builtIn {
            show(.volume, symbol: SystemGlyphs.audioDevice(name: device.name, transport: device.transport))
        } else if let old = before[.volume], let new = drawn[.volume], old.fraction != new.fraction || old.isOff != new.isOff, output == lastOutput {
            show(.volume, symbol: nil)
        } else if let old = before[.wifi], let new = drawn[.wifi], old.isOff != new.isOff {
            show(.wifi, symbol: nil)
        }
    }

    private func arrived(_ device: BluetoothReader.Device) {
        guard Preferences.oneIconMoments, device.percent != nil else { return }
        show(.bluetooth, symbol: device.symbol)
    }

    private func show(_ reading: MacReading, symbol: String?) {
        guard unfolding == 0, panel == nil else { return }
        let isSame = moment?.reading == reading && moment?.symbol == symbol
        moment = (reading, symbol)
        redraw(crossing: !isSame)
        momentEnd?.cancel()
        momentEnd = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled, let self else { return }
            self.moment = nil
            self.redraw(crossing: true)
        }
    }

    // MARK: Clicks

    @objc private func clicked(_ button: NSStatusBarButton) {
        hover?.cancel()
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            closePanel()
            // Given to the item for one click, so macOS places it as any other menu of the menu bar.
            item?.menu = menu()
            button.performClick(nil)
            item?.menu = nil
            return
        }
        let reading = readingUnderPointer
        if let panel {
            // A second click closes it; one on another reading goes to its page.
            if let reading, panel.reading != reading, Preferences.oneIconPanelShows(reading) { panel.show(reading) } else { closePanel() }
            return
        }
        openPanel(reading.flatMap { Preferences.oneIconPanelShows($0) ? $0 : nil })
    }

    func openPanel(_ reading: MacReading?) {
        guard let button = item?.button, let window = button.window, panel == nil else { return }
        let panel = OneIconPanelController(icon: self, reading: reading) { [weak self] in self?.panelClosed() }
        self.panel = panel
        readersPending = false
        readings.need(needed, watched: true)
        button.highlight(false)
        panel.open(under: window.convertToScreen(button.convert(button.bounds, to: nil)), on: window.screen ?? NSScreen.main)
    }

    func closePanel() { panel?.close() }

    private func panelClosed() {
        panel = nil
        readings.need(needed, watched: isUnfolded)
        guard let button = item?.button, let window = button.window else { return }
        let frame = window.convertToScreen(button.convert(button.bounds, to: nil))
        if !frame.contains(NSEvent.mouseLocation) { pointerLeft() }
    }

    // MARK: Profiles and menu

    var profiles: [OneIconProfile] { OneIconProfile.builtIn + Preferences.oneIconProfiles }
    var current: OneIconProfile? { profiles.first { $0.setup == setup } }

    func use(_ profile: OneIconProfile) { Preferences.oneIconSetup = profile.setup }

    private func menu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.addItem(.sectionHeader(title: String(localized: "Profile", bundle: .module)))
        for profile in profiles {
            let entry = ClosureMenuItem(title: profile.title) { [weak self] in self?.use(profile) }
            entry.state = profile.id == current?.id ? .on : .off
            menu.addItem(entry)
        }
        menu.addItem(.separator())
        menu.addItem(ClosureMenuItem(title: String(localized: "Icon Settings…", bundle: .module)) { SettingsWindow.shared.show(.oneIcon) })
        menu.addItem(ClosureMenuItem(title: String(localized: "Turn the Icon Off", bundle: .module)) { Preferences.oneIconEnabled = false })
        return menu
    }

    #if DEBUG
    /// For pictures: the icon with fixed values, `folded`, `unfolded`, or with its panel open on a page.
    func showDemo(_ what: String) {
        readings.showDemo()
        redraw(crossing: false)
        guard what != "folded" else { return }
        unfold()
        if what == "panel" { openPanel(nil) } else if let reading = MacReading(rawValue: what) { openPanel(reading) }
    }
    #endif
}

extension OneIconProfile {
    /// The name in the person's language for the ones that come with Col, theirs as they wrote it.
    var title: String {
        switch id {
        case "everyday": String(localized: "Everyday", bundle: .module)
        case "work": String(localized: "Work", bundle: .module)
        case "travel": String(localized: "Travel", bundle: .module)
        case "minimal": String(localized: "Minimal", bundle: .module)
        default: name
        }
    }

    var isBuiltIn: Bool { Self.builtIn.contains { $0.id == id } }
}

/// Tells where the pointer is over the icon, without taking its clicks.
private final class OneIconPointer: NSView {
    var onMove: (() -> Void)?
    var onExit: (() -> Void)?
    var isActive = true

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { if isActive { onMove?() } }
    override func mouseMoved(with event: NSEvent) { if isActive { onMove?() } }
    override func mouseExited(with event: NSEvent) { if isActive { onExit?() } }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

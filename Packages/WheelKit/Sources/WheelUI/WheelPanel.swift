import AppKit
import WheelEngine

/// The window the wheel is in. It never takes the keyboard, so the drag and the app it comes from stay in charge.
final class WheelWindow: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Follows the dragged file over the petals and takes it in.
final class WheelDropView: NSView {
    let wheel = WheelView(frame: .zero)
    var onMove: ((Int?) -> Void)?
    var onDrop: ((Int, [URL]) -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        addSubview(wheel)
        registerForDraggedTypes([.fileURL])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    private func follow(_ sender: NSDraggingInfo) -> NSDragOperation {
        if wheel.point(at: wheel.convert(sender.draggingLocation, from: nil)) { onMove?(wheel.highlighted) }
        return wheel.highlighted == nil ? [] : Self.operation(among: sender.draggingSourceOperationMask)
    }

    /// The plainest operation the source allows. Never a move: some sources then erase the original themselves.
    static func operation(among allowed: NSDragOperation) -> NSDragOperation {
        for operation in [NSDragOperation.generic, .copy, .link] where allowed.contains(operation) { return operation }
        return []
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { follow(sender) }
    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation { follow(sender) }
    override func draggingExited(_ sender: NSDraggingInfo?) {
        if wheel.point(at: nil) { onMove?(nil) }
    }

    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool { wheel.highlighted != nil }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let petal = wheel.highlighted,
              let files = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
              !files.isEmpty else { return false }
        onDrop?(petal, files)
        return true
    }
}

/// The wheel: waits for a file drag and a key, opens under the pointer, and runs the petal the file lands on.
@MainActor
public final class WheelController {
    public struct Options {
        /// The wheels that are on, and their keys.
        public var keys = WheelKeys.standard
        public var style = WheelStyle.glass
        public var accent = NSColor.controlAccentColor
        public var sounds = true
        public var haptics = true

        public init() {}
    }

    public var options = Options() { didSet { watch.keys = options.keys } }
    /// The petals for these files, in order, with the ones Settings turned off already left out.
    public var petals: (WheelMode, [URL]) -> [Petal] = { _, _ in [] }
    /// A wheel was asked for files it has no petal for.
    public var onNothing: ((WheelMode, [URL]) -> Void)?

    private let watch = DragWatch()
    private let sounds = WheelSounds()
    private var window: WheelWindow?
    private var drop: WheelDropView?
    private var shown: [Petal] = []
    private var centre: CGPoint = .zero
    private var closing: DispatchWorkItem?

    public init() {
        watch.onEvent = { [weak self] event in
            switch event {
            case .open(let mode, let files): self?.open(mode, for: files)
            case .close: self?.close()
            case .ended: self?.released()
            }
        }
    }

    public var isRunning: Bool { watch.isRunning }
    public var isOpen: Bool { !shown.isEmpty }

    public func start() { watch.start() }

    public func stop() {
        watch.stop()
        close()
    }

    // MARK: Opening

    /// Opens a wheel for files, under the pointer or around `point`.
    public func open(_ mode: WheelMode, for files: [URL], at point: CGPoint? = nil) {
        let petals = petals(mode, files)
        guard !petals.isEmpty else {
            close()
            onNothing?(mode, files)
            return
        }
        closing?.cancel()
        closing = nil
        // Changing wheels keeps the place.
        let isSwitching = isOpen
        if !isSwitching { centre = point ?? NSEvent.mouseLocation }
        shown = petals

        let (window, drop) = made()
        drop.wheel.style = options.style
        drop.wheel.accent = options.accent
        drop.wheel.show(petals.map { WheelItem(id: $0.id, title: $0.title, symbol: $0.symbol) }, detail: WheelDetail.text(for: files))
        let screen = NSScreen.screens.first { $0.frame.contains(centre) } ?? NSScreen.main
        window.setFrame(Self.frame(around: centre, layout: drop.wheel.layout, within: screen?.visibleFrame), display: true)
        drop.wheel.setFrameOrigin(.zero)

        if options.sounds {
            sounds.prepare()
            sounds.play(isSwitching ? .tick : .open)
        }
        drop.wheel.bloom()
        window.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = isSwitching ? 0 : 0.1
            window.animator().alphaValue = 1
        }
    }

    /// The wheel centred on a point, moved just enough for its glass to stay on the screen.
    static func frame(around point: CGPoint, layout: WheelLayout, within visible: CGRect?) -> CGRect {
        var centre = point
        if let visible, visible.width > layout.radius * 2, visible.height > layout.radius * 2 {
            let room = visible.insetBy(dx: layout.radius + 4, dy: layout.radius + 4)
            centre.x = min(max(centre.x, room.minX), room.maxX)
            centre.y = min(max(centre.y, room.minY), room.maxY)
        }
        return CGRect(x: (centre.x - layout.side / 2).rounded(), y: (centre.y - layout.side / 2).rounded(), width: layout.side, height: layout.side)
    }

    private func made() -> (WheelWindow, WheelDropView) {
        if let window, let drop { return (window, drop) }
        let window = WheelWindow(contentRect: CGRect(x: 0, y: 0, width: 300, height: 300), styleMask: [.borderless, .nonactivatingPanel],
                                 backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.level = .popUpMenu
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.animationBehavior = .none
        window.alphaValue = 0
        window.collectionBehavior = [.canJoinAllSpaces, .transient, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        let drop = WheelDropView(frame: .zero)
        drop.onMove = { [weak self] petal in self?.moved(to: petal) }
        drop.onDrop = { [weak self] petal, files in self?.dropped(files, on: petal) }
        window.contentView = drop
        self.window = window
        self.drop = drop
        return (window, drop)
    }

    // MARK: During the drag

    private func moved(to petal: Int?) {
        guard let petal, shown.indices.contains(petal) else { return }
        if options.sounds { sounds.play(.tick) }
        if options.haptics { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
        if NSWorkspace.shared.isVoiceOverEnabled {
            NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                                 userInfo: [.announcement: shown[petal].title, .priority: NSAccessibilityPriorityLevel.high.rawValue])
        }
    }

    private func dropped(_ files: [URL], on index: Int) {
        guard shown.indices.contains(index) else { return }
        let petal = shown[index]
        if options.sounds { sounds.play(.drop) }
        if options.haptics { NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now) }
        close(chosen: index)
        WheelEngine.perform(petal, on: files)
    }

    /// The button is up. Over a petal the drop itself follows in a moment, and closes the wheel; anywhere else the
    /// wheel has nothing left to wait for.
    private func released() {
        guard isOpen, closing == nil else { return }
        guard drop?.wheel.highlighted != nil else { return close() }
        let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.close() } }
        closing = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: work)
    }

    /// Lights a petal, then drops the files on it, as a hand would: for films and for trying a petal from a script.
    public func play(_ petal: String, with files: [URL]) {
        guard let index = shown.firstIndex(where: { $0.id == petal }) else { return }
        drop?.wheel.highlight(index)
        moved(to: index)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.shown.indices.contains(index), self.shown[index].id == petal else { return }
                self.dropped(files, on: index)
            }
        }
    }

    // MARK: Closing

    public func close() { close(chosen: nil) }

    private func close(chosen: Int?) {
        guard isOpen, let window, let drop else { return }
        closing?.cancel()
        shown = []
        let duration = chosen == nil ? 0.13 : 0.22
        drop.wheel.fold(chosen: chosen, duration: duration)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            window.animator().alphaValue = 0
        }
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.closing = nil
                window.orderOut(nil)
            }
        }
        closing = work
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
        // Once the last sound has died away, nothing stays awake for the next.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            MainActor.assumeIsolated { if let self, !self.isOpen { self.sounds.rest() } }
        }
    }
}

/// What the middle of the wheel says: how heavy the files are.
enum WheelDetail {
    static func text(for files: [URL]) -> String {
        var bytes: Int64 = 0
        for file in files {
            let values = try? file.resourceValues(forKeys: [.fileSizeKey, .isDirectoryKey])
            // Weighing a folder means walking through it: it goes by its name's place in the Finder instead.
            if values?.isDirectory == true { return files.count == 1 ? "" : "\(files.count)" }
            bytes += Int64(values?.fileSize ?? 0)
        }
        return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}

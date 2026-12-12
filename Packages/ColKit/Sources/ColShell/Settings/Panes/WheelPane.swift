import ColCore
import SwiftUI
import WheelEngine
import WheelUI

/// Settings, Wheel: the switch, the three wheels and their keys, how it looks and sounds, what becomes of a result, and
/// every petal one by one.
struct WheelPane: View {
    @State private var isOn = Preferences.wheelEnabled
    @State private var mode = WheelMode.convert
    @State private var sample = WheelSample.image
    @State private var style = Preferences.wheelStyle
    @State private var sounds = Preferences.wheelSounds
    @State private var haptics = Preferences.wheelHaptics
    @State private var opensIsland = Preferences.wheelOpensIsland
    @State private var fillsShelf = Preferences.wheelFillsShelf
    /// Moves at each change of the petals or the keys, which live in Preferences.
    @State private var edits = 0

    var body: some View {
        PaneScaffold(pane: .wheel) {
            Section {
                IconToggle(symbol: "circle.hexagongrid.fill", tint: SettingsPane.wheel.tint, title: "Open a wheel on the files you drag",
                           detail: "Start dragging a file, tap a key, and drop it on a petal. The original never changes: what is made lands beside it.",
                           isOn: $isOn)
                    .onChange(of: isOn) { Preferences.wheelEnabled = isOn }
            } footer: {
                Text("Works in the Finder, on the desktop and in any app whose files you can drag. Everything happens on this Mac, and Col asks for no permission for it.", bundle: .module)
            }
            if isOn {
                preview
                wheels
                look
                results
                ForEach(WheelMode.allCases, id: \.self) { petals(of: $0) }
                mediaTools
            }
        }
    }

    // MARK: Preview

    private var preview: some View {
        Section {
            VStack(spacing: 12) {
                WheelStage(items: items, style: style, edits: edits)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                HStack {
                    Picker(selection: $mode) {
                        ForEach(WheelMode.allCases, id: \.self) { Text($0.name).tag($0) }
                    } label: {
                        Text("Wheel", bundle: .module)
                    }
                    .pickerStyle(.segmented)
                    Picker(selection: $sample) {
                        ForEach(WheelSample.allCases, id: \.self) { Text($0.title, bundle: .module).tag($0) }
                    } label: {
                        Text("File", bundle: .module)
                    }
                    .fixedSize()
                }
                .labelsHidden()
            }
            .padding(.vertical, 4)
        }
    }

    private var items: [WheelItem] {
        FileWheel.shared.petals(mode, for: [sample.file]).map { WheelItem(id: $0.id, title: $0.title, symbol: $0.symbol) }
    }

    // MARK: The wheels

    private var wheels: some View {
        Section {
            ForEach(WheelMode.allCases, id: \.self) { mode in
                IconRow(symbol: mode.symbol, tint: SettingsPane.wheel.tint, title: Text(mode.name), detail: Text(mode.summary)) {
                    HStack(spacing: 10) {
                        Picker(selection: key(of: mode)) {
                            ForEach(WheelKeys.Key.allCases, id: \.self) { Text(verbatim: "\($0.sign) \($0.name)").tag($0) }
                        } label: {
                            Text("Key", bundle: .module)
                        }
                        .labelsHidden()
                        .fixedSize()
                        .disabled(!Preferences.wheelShows(mode))
                        Toggle(isOn: shown(mode)) { Text(mode.name) }
                            .labelsHidden()
                    }
                }
            }
        } header: {
            Text("The three wheels", bundle: .module)
        } footer: {
            Text("Tap the key once the file is moving: you can let go of it straight away. Another wheel’s key switches to it; the same key again, or Esc, puts the wheel away.", bundle: .module)
        }
        .id(edits)
    }

    private func key(of mode: WheelMode) -> Binding<WheelKeys.Key> {
        Binding { Preferences.wheelKey(mode) } set: { Preferences.setWheelKey($0, for: mode); edits += 1 }
    }

    private func shown(_ mode: WheelMode) -> Binding<Bool> {
        Binding { Preferences.wheelShows(mode) } set: { Preferences.setWheel(mode, shown: $0); edits += 1 }
    }

    // MARK: Look and results

    private var look: some View {
        Section {
            Picker(selection: $style) {
                Text("Frosted glass", bundle: .module).tag(WheelStyle.glass)
                Text("Black, like the island", bundle: .module).tag(WheelStyle.black)
            } label: {
                Text("Look", bundle: .module)
            }
            .pickerStyle(.segmented)
            .onChange(of: style) { Preferences.wheelStyle = style }
            IconToggle(symbol: "speaker.wave.2.fill", tint: .blue, title: "Sounds", detail: "A soft tick from petal to petal, two notes as the file lands.", isOn: $sounds)
                .onChange(of: sounds) { Preferences.wheelSounds = sounds }
            IconToggle(symbol: "hand.tap.fill", tint: .gray, title: "Taps under the finger", detail: "On trackpads that can.", isOn: $haptics)
                .onChange(of: haptics) { Preferences.wheelHaptics = haptics }
        } header: {
            Text("Look and feel", bundle: .module)
        }
    }

    private var results: some View {
        Section {
            IconToggle(symbol: "macbook", tint: .indigo, title: "Open the island on the result",
                       detail: "The new file shows for a moment, ready to be dragged on, shown in the Finder or undone. Off, the closed island only says it is done.", isOn: $opensIsland)
                .onChange(of: opensIsland) { Preferences.wheelOpensIsland = opensIsland }
            IconToggle(symbol: "tray.full.fill", tint: .orange, title: "Keep results on the shelf too", isOn: $fillsShelf)
                .onChange(of: fillsShelf) { Preferences.wheelFillsShelf = fillsShelf }
        } header: {
            Text("When it is done", bundle: .module)
        }
    }

    // MARK: Petals

    private func petals(of mode: WheelMode) -> some View {
        let all = FileWheel.catalogue.filter { $0.mode == mode }
        let groups = mode == .actions ? [PetalGroup.files] : PetalGroup.allCases
        return Section {
            ForEach(groups, id: \.self) { group in
                let choices = all.filter { $0.group == group }
                if !choices.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        if groups.count > 1 {
                            Text(group.title)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: mode == .convert ? 84 : 138), spacing: 8)], alignment: .leading, spacing: 8) {
                            ForEach(choices) { choice in
                                Toggle(isOn: has(choice.id)) {
                                    HStack(spacing: 6) {
                                        if let symbol = choice.symbol {
                                            Image(systemName: symbol).frame(width: 16)
                                        }
                                        Text(verbatim: choice.title).lineLimit(1).minimumScaleFactor(0.8)
                                    }
                                }
                                .toggleStyle(PetalToggleStyle())
                            }
                        }
                    }
                    .padding(.vertical, 3)
                }
            }
        } header: {
            HStack {
                switch mode {
                case .convert: Text("Formats on the wheel", bundle: .module)
                case .tools: Text("Tools on the wheel", bundle: .module)
                case .actions: Text("Actions on the wheel", bundle: .module)
                }
                Spacer()
                let allOn = all.allSatisfy { Preferences.wheelHas($0.id) }
                Button {
                    Preferences.setWheelPetals(all.map(\.id), on: !allOn)
                    edits += 1
                } label: {
                    allOn ? Text("Turn all off", bundle: .module) : Text("Turn all on", bundle: .module)
                }
                .buttonStyle(.link)
                .font(.callout)
            }
        } footer: {
            if mode == .actions {
                Button {
                    Preferences.resetWheelPetals()
                    edits += 1
                } label: {
                    Text("Back to Col’s Choice", bundle: .module)
                }
            }
        }
        .id("\(mode.rawValue).\(edits)")
    }

    private func has(_ petal: String) -> Binding<Bool> {
        Binding { Preferences.wheelHas(petal) } set: { Preferences.setWheelPetal(petal, on: $0); edits += 1 }
    }

    private var mediaTools: some View {
        Section { MediaToolsRow() } header: {
            Text("Sound and video", bundle: .module)
        } footer: {
            Text("Sound and video need ffmpeg, a free program. Col’s own build comes from its GitHub page, is checked before it is used, and stays in Col’s folder.", bundle: .module)
        }
    }
}

/// The sound and video tools: where they are, and the button that fetches or removes them.
private struct MediaToolsRow: View {
    @State private var state = WheelEngine.mediaTools

    var body: some View {
        IconRow(symbol: "film.fill", tint: .pink, title: Text("Sound and video tools", bundle: .module), detail: detail) {
            switch state {
            case .absent, .failed:
                Button { WheelEngine.fetchMediaTools() } label: { Text("Download Now", bundle: .module) }
            case .downloading, .installing:
                HStack(spacing: 10) {
                    if case .downloading(let fraction?) = state {
                        ProgressView(value: min(1, fraction)).frame(width: 90)
                    } else {
                        ProgressView().controlSize(.small)
                    }
                    Button { WheelEngine.cancelMediaTools() } label: { Text("Cancel", bundle: .module) }
                }
            case .own:
                Button { try? WheelEngine.removeMediaTools() } label: { Text("Remove", bundle: .module) }
            case .theirs, .unsupported:
                EmptyView()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: WheelEngine.mediaToolsDidChange)) { _ in state = WheelEngine.mediaTools }
        .onAppear { state = WheelEngine.mediaTools }
    }

    private var detail: Text {
        func size(_ bytes: Int64) -> String { ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file) }
        return switch state {
        case .absent: Text("Downloaded the first time a petal needs them: \(size(WheelEngine.mediaToolsSize)).", bundle: .module)
        case .downloading, .installing: Text("On their way…", bundle: .module)
        case .failed(let message): Text(verbatim: message)
        case .own(let bytes): Text("Ready, \(size(bytes)) on this Mac.", bundle: .module)
        case .theirs(let path): Text("Col uses the ffmpeg you installed: \(path)", bundle: .module)
        case .unsupported: Text("Col’s build needs a Mac with Apple silicon. Install ffmpeg yourself and Col uses it.", bundle: .module)
        }
    }
}

/// A petal as a key to press: lit when it is on the wheel.
private struct PetalToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            configuration.label
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(configuration.isOn ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
                .padding(.horizontal, 9)
                .frame(maxWidth: .infinity, minHeight: 28, alignment: .center)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(configuration.isOn ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(Color.primary.opacity(0.07)))
                )
                .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(configuration.isOn ? [.isToggle, .isSelected] : .isToggle)
    }
}

/// What is dragged in the preview.
enum WheelSample: CaseIterable {
    case image, pdf, document, table, video, sound

    var title: LocalizedStringKey {
        switch self {
        case .image: "A picture"
        case .pdf: "A PDF"
        case .document: "A document"
        case .table: "A spreadsheet"
        case .video: "A video"
        case .sound: "A sound"
        }
    }

    /// Only its name counts: nothing is read.
    var file: URL {
        let name = switch self {
        case .image: "photo.heic"
        case .pdf: "file.pdf"
        case .document: "letter.docx"
        case .table: "table.csv"
        case .video: "clip.mp4"
        case .sound: "voice.wav"
        }
        return URL(fileURLWithPath: "/dev/null/\(name)")
    }
}

extension WheelMode {
    var name: LocalizedStringResource {
        switch self {
        case .convert: LocalizedStringResource("Convert", bundle: .settings)
        case .tools: LocalizedStringResource("Tools", bundle: .settings)
        case .actions: LocalizedStringResource("Actions", bundle: .settings)
        }
    }

    var summary: LocalizedStringResource {
        switch self {
        case .convert: LocalizedStringResource("The same file in another format.", bundle: .settings)
        case .tools: LocalizedStringResource("Compress, crop, annotate, trim, merge…", bundle: .settings)
        case .actions: LocalizedStringResource("AirDrop, copy, move, keep floating…", bundle: .settings)
        }
    }

    var symbol: String {
        switch self {
        case .convert: "arrow.triangle.2.circlepath"
        case .tools: "wrench.and.screwdriver.fill"
        case .actions: "paperplane.fill"
        }
    }
}

extension WheelKeys.Key {
    var name: String {
        switch self {
        case .shift: String(localized: "Shift", bundle: .module)
        case .command: String(localized: "Command", bundle: .module)
        case .control: String(localized: "Control", bundle: .module)
        case .option: String(localized: "Option", bundle: .module)
        }
    }
}

extension PetalGroup {
    var title: LocalizedStringResource {
        switch self {
        case .images: LocalizedStringResource("Pictures", bundle: .settings)
        case .documents: LocalizedStringResource("Documents and PDFs", bundle: .settings)
        case .media: LocalizedStringResource("Sound and video", bundle: .settings)
        case .files: LocalizedStringResource("Archives", bundle: .settings)
        }
    }
}

/// The real wheel on the Mac's own wallpaper. The pointer lights its petals, as a dragged file would.
private struct WheelStage: NSViewRepresentable {
    let items: [WheelItem]
    let style: WheelStyle
    let edits: Int

    func makeNSView(context: Context) -> WheelStageView { WheelStageView() }
    func updateNSView(_ view: WheelStageView, context: Context) { view.show(items, style: style) }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: WheelStageView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 460, height: WheelLayout(count: max(items.count, 1)).radius * 2 + 44)
    }
}

final class WheelStageView: NSView {
    private let wheel = WheelView(frame: .zero)
    private var items: [WheelItem] = []

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = true
        layer?.contentsGravity = .resizeAspectFill
        wheel.blendsWithinWindow = true
        addSubview(wheel)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { DesktopPicture.letGo(self) } else { paper() }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        paper()
    }

    private func paper() {
        guard let screen = window?.screen ?? NSScreen.main else { return }
        let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        layer?.contents = DesktopPicture.image(for: screen, dark: dark, holder: self)
    }

    func show(_ items: [WheelItem], style: WheelStyle) {
        wheel.style = style
        wheel.accent = .controlAccentColor
        guard items != self.items else { return }
        let first = self.items.isEmpty
        self.items = items
        wheel.show(items, detail: ByteCountFormatter.string(fromByteCount: 2_200_000, countStyle: .file))
        needsLayout = true
        if !first { wheel.bloom() }
    }

    override func layout() {
        super.layout()
        wheel.setFrameOrigin(CGPoint(x: ((bounds.width - wheel.frame.width) / 2).rounded(), y: ((bounds.height - wheel.frame.height) / 2).rounded()))
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    }

    override func mouseMoved(with event: NSEvent) { wheel.point(at: wheel.convert(event.locationInWindow, from: nil)) }
    override func mouseExited(with event: NSEvent) { wheel.point(at: nil) }
}

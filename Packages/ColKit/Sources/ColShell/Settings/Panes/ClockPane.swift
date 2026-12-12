import AppKit
import ColClockFaces
import SwiftUI
import UniformTypeIdentifiers

/// Settings, Col Clock: the face of the screen saver, shown as the screen will show it, by day and by night.
struct ClockPane: View {
    @State private var model: ClockModel
    @State private var night: Bool
    @State private var picking = false

    init(store: ClockStore = ClockStore(), night: Bool = false) {
        _model = State(initialValue: ClockModel(store: store))
        _night = State(initialValue: night)
    }

    var body: some View {
        PaneScaffold(pane: .clock) {
            Section {
                preview
                faces
            } footer: {
                if model.failed { Text("Col could not read this picture.", bundle: .module) }
            }
            if model.settings.face != .picture || model.settings.picture != nil { look }
            if model.settings.face == .picture, model.settings.picture != nil, model.art?.hasHands == false { placing }
            ClockSaverSection()
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.image]) { result in
            if case .success(let url) = result { model.add(url) }
        }
        .onAppear { model.prepare() }
        .onDisappear { model.release() }
    }

    // MARK: The screen

    private var preview: some View {
        ClockPreview(settings: model.settings, art: model.art, night: night)
            .aspectRatio(16 / 10, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.white.opacity(0.12)))
            .overlay(alignment: .topTrailing) {
                Picker(selection: $night) {
                    Image(systemName: "sun.max.fill").accessibilityLabel(Text("Day", bundle: .module)).tag(false)
                    Image(systemName: "moon.fill").accessibilityLabel(Text("Night", bundle: .module)).tag(true)
                } label: { EmptyView() }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                    .padding(10)
            }
            .gesture(model.canPlace ? drag : nil)
            .padding(.vertical, 4)
    }

    /// The picture follows the pointer.
    private var drag: some Gesture {
        DragGesture(minimumDistance: 1)
            .onChanged { model.move(by: $0.translation) }
            .onEnded { _ in model.settle() }
    }

    private var faces: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 128), spacing: 12)], spacing: 12) {
            ForEach(ClockModel.drawn) { face in
                Tile(name: Text(face.name), content: .image(model.thumbnails[face.rawValue]), isOn: model.settings.face == face) { model.choose(face) }
            }
            ForEach(model.settings.pictures) { picture in
                Tile(name: picture.name.map { Text(verbatim: $0) } ?? Text("My picture", bundle: .module), content: .image(model.thumbnails[picture.id]),
                     isOn: model.settings.face == .picture && model.settings.picture?.id == picture.id) {
                    model.choose(picture)
                }
                .contextMenu { Button(role: .destructive) { model.remove(picture) } label: { Text("Remove This Picture", bundle: .module) } }
            }
            Tile(name: Text("Add a Picture…", bundle: .module), content: .plus, isOn: false) { picking = true }
        }
        .padding(.vertical, 4)
        .task(id: model.settings) { await model.drawThumbnails() }
    }

    // MARK: Its look

    private var look: some View {
        Section {
            if model.settings.face.hasColour {
                IconRow(symbol: "paintpalette.fill", tint: .pink, title: Text("Colour", bundle: .module)) {
                    Swatches(values: ClockColour.allCases, selection: $model.settings.colour, name: \.name) { $0.swatch(on: model.settings.face) }
                }
            }
            if model.settings.face.isAnalog, model.art?.picture.night == nil || model.settings.face != .picture {
                IconRow(symbol: "sparkle", tint: .green, title: Text("Night glow", bundle: .module)) {
                    Swatches(values: ClockGlow.allCases, selection: $model.settings.glow, name: \.name) { $0.swatch }
                }
            }
            IconRow(symbol: "moon.fill", tint: .indigo, title: Text("Lights out", bundle: .module),
                    detail: model.settings.face.isAnalog ? Text("The clock goes dark, its hands and its markers glow.", bundle: .module) : Text("The clock dims.", bundle: .module)) {
                Picker(selection: $model.settings.night) {
                    Text("From 8 pm to 7 am", bundle: .module).tag(ClockNight.automatic)
                    Text("Always dark", bundle: .module).tag(ClockNight.always)
                    Text("Always lit", bundle: .module).tag(ClockNight.never)
                } label: { EmptyView() }
                    .labelsHidden()
                    .fixedSize()
            }
            if model.settings.face != .picture {
                IconToggle(symbol: "calendar", tint: .red, title: "Show the date", isOn: $model.settings.showsDate)
            }
            if [.wall, .pilot, .flip].contains(model.settings.face) || (model.settings.face == .picture && model.settings.picture?.shape != .full) {
                IconToggle(symbol: "stopwatch.fill", tint: .orange, title: "Show the seconds", isOn: $model.settings.showsSeconds)
            }
        }
    }

    private var placing: some View {
        Section {
            Picker(selection: model.picture(\.shape)) {
                Text("In a steel case", bundle: .module).tag(ClockPicture.Shape.cased)
                Text("Round", bundle: .module).tag(ClockPicture.Shape.round)
                Text("Cut out, on a wall", bundle: .module).tag(ClockPicture.Shape.free)
                Text("Over the whole screen", bundle: .module).tag(ClockPicture.Shape.full)
            } label: { Text("Picture", bundle: .module) }
            Slider(value: model.picture(\.zoom), in: ClockPicture.zooms) { Text("Size", bundle: .module) }
            Slider(value: model.picture(\.reach), in: ClockPicture.reaches) { Text("Length of the hands", bundle: .module) }
            Picker(selection: model.picture(\.hands)) {
                Text("Steel", bundle: .module).tag(ClockPicture.Hands.steel)
                Text("Black", bundle: .module).tag(ClockPicture.Hands.black)
            } label: { Text("Hands", bundle: .module) }
                .pickerStyle(.segmented)
        } footer: {
            Text("Drag the picture in the preview to put its centre under the hands. A dial without hands works best. Your pictures stay on this Mac.", bundle: .module)
        }
    }
}

// MARK: Pieces

/// A face to pick, drawn as it looks.
private struct Tile: View {
    enum Content { case image(CGImage?), plus }
    let name: Text
    let content: Content
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Group {
                    switch content {
                    case .image(let image?):
                        Image(decorative: image, scale: 2).resizable().interpolation(.high)
                    case .image(nil):
                        Color.primary.opacity(0.06)
                    case .plus:
                        ZStack {
                            Color.primary.opacity(0.06)
                            Image(systemName: "plus").font(.system(size: 20, weight: .medium)).foregroundStyle(.secondary)
                        }
                    }
                }
                .aspectRatio(16 / 10, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .padding(3)
                .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(isOn ? Color.accentColor : .clear, lineWidth: 2.5))
                name
                    .font(.system(size: 11.5, weight: isOn ? .semibold : .regular))
                    .foregroundStyle(isOn ? .primary : .secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
    }
}

/// Discs of colour, one of them picked.
private struct Swatches<Value: Hashable & Identifiable>: View {
    let values: [Value]
    @Binding var selection: Value
    let name: KeyPath<Value, LocalizedStringResource>
    let colour: (Value) -> NSColor

    var body: some View {
        HStack(spacing: 8) {
            ForEach(values) { value in
                Button { selection = value } label: {
                    Circle()
                        .fill(Color(nsColor: colour(value)))
                        .overlay(Circle().strokeBorder(Color.primary.opacity(0.18)))
                        .frame(width: 20, height: 20)
                        .padding(3)
                        .overlay(Circle().strokeBorder(selection == value ? Color.accentColor : .clear, lineWidth: 2))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(Text(value[keyPath: name]))
                .accessibilityLabel(Text(value[keyPath: name]))
                .accessibilityAddTraits(selection == value ? .isSelected : [])
            }
        }
    }
}

/// The clock itself, running.
private struct ClockPreview: NSViewRepresentable {
    let settings: ClockSettings
    let art: ClockArt?
    let night: Bool

    @MainActor
    final class Coordinator {
        var ticking: Task<Void, Never>?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> ClockFaceView {
        let view = ClockFaceView(frame: .zero, settings: settings, art: art)
        view.lighting = night ? .night : .day
        view.start()
        context.coordinator.ticking = Task { [weak view] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                view?.tick()
            }
        }
        return view
    }

    func updateNSView(_ view: ClockFaceView, context: Context) {
        view.show(settings, art: art)
        view.lighting = night ? .night : .day
    }

    static func dismantleNSView(_ view: ClockFaceView, coordinator: Coordinator) {
        coordinator.ticking?.cancel()
        view.stop()
    }
}

/// Col's clock as the Mac's screen saver: installed into the user's Screen Savers, then chosen in System Settings.
private struct ClockSaverSection: View {
    @State private var installed = ClockSaver.isInstalled
    @State private var failed = false

    var body: some View {
        Section {
            IconRow(symbol: "display", tint: .indigo, title: Text("Screen Saver", bundle: .module),
                    detail: failed ? Text("Col could not copy the screen saver into your Library.", bundle: .module)
                        : Text("Col keeps it up to date with each new version. Pick it in System Settings, where you choose your screen saver.", bundle: .module)) {
                if installed {
                    Button { ClockSaver.openSettings() } label: { Text("Choose in System Settings…", bundle: .module) }
                } else {
                    Button {
                        failed = !ClockSaver.install()
                        installed = ClockSaver.isInstalled
                        if installed { ClockSaver.openSettings() }
                    } label: { Text("Install…", bundle: .module) }
                        .disabled(!ClockSaver.isAvailable)
                }
            }
            if installed {
                Button(role: .destructive) {
                    ClockSaver.remove()
                    installed = ClockSaver.isInstalled
                } label: { Text("Remove Col Clock", bundle: .module) }
            }
        }
    }
}

// MARK: Model

/// The clock's settings while their pane is open. Every change is written at once: the screen saver reads them there.
@MainActor
@Observable
final class ClockModel {
    /// The faces Col draws itself.
    static let drawn = ClockFace.allCases.filter { $0 != .picture }

    var settings: ClockSettings {
        didSet {
            guard settings != oldValue else { return }
            if settings.picture?.id != oldValue.picture?.id || settings.face != oldValue.face { loadArt() }
            // A drag changes them many times a second: they are written when it ends.
            if dragged == nil { try? store.save(settings) }
        }
    }
    private(set) var art: ClockArt?
    private(set) var failed = false
    @ObservationIgnored private let store: ClockStore
    /// One for each face and each picture, and the look each was drawn for.
    private(set) var thumbnails: [String: CGImage] = [:]
    @ObservationIgnored private var looks: [String: String] = [:]
    @ObservationIgnored private var smallArt: [String: ClockArt] = [:]
    @ObservationIgnored private var dragged: (x: Double, y: Double)?

    init(store: ClockStore = ClockStore()) {
        self.store = store
        settings = store.load()
    }

    /// Reads the picture chosen, once the pane is on screen: SwiftUI makes a model each time it describes the pane.
    func prepare() {
        if art == nil { loadArt() }
    }

    private func loadArt() {
        art = settings.face == .picture ? store.art(for: settings.picture, side: 1600) : nil
    }

    /// The pictures are large: none stays in memory once the pane is gone.
    func release() {
        settle()
        art = nil
        thumbnails = [:]
        looks = [:]
        smallArt = [:]
    }

    func choose(_ face: ClockFace) { settings.face = face }

    func choose(_ picture: ClockPicture) {
        var next = settings
        next.face = .picture
        next.pictureID = picture.id
        settings = next
    }

    func add(_ url: URL) {
        let opened = url.startAccessingSecurityScopedResource()
        defer { if opened { url.stopAccessingSecurityScopedResource() } }
        guard let picture = try? store.add(url) else { failed = true; return }
        failed = false
        var next = settings
        next.face = .picture
        next.picture = picture
        settings = next
    }

    func remove(_ picture: ClockPicture) {
        var next = settings
        next.pictures.removeAll { $0.id == picture.id }
        if next.pictureID == picture.id {
            next.pictureID = nil
            if next.face == .picture { next.face = .quiet }
        }
        settings = next
        thumbnails[picture.id] = nil
        looks[picture.id] = nil
        smallArt[picture.id] = nil
        store.remove(picture.id)
    }

    func picture<Value>(_ key: WritableKeyPath<ClockPicture, Value>) -> Binding<Value> {
        Binding { (self.settings.picture ?? ClockPicture(id: ""))[keyPath: key] } set: { value in
            guard var picture = self.settings.picture else { return }
            picture[keyPath: key] = value
            self.settings.picture = picture
        }
    }

    // MARK: Placing

    var canPlace: Bool { settings.face == .picture && art?.hasHands == false }

    /// The preview is some five hundred points wide: a drag across its height moves the picture by as much.
    func move(by translation: CGSize) {
        guard var picture = settings.picture else { return }
        let start = dragged ?? (picture.x, picture.y)
        dragged = start
        picture.x = min(max(start.x + translation.width / 160, -4), 4)
        picture.y = min(max(start.y - translation.height / 160, -4), 4)
        settings.picture = picture
    }

    func settle() {
        guard dragged != nil else { return }
        dragged = nil
        try? store.save(settings)
    }

    // MARK: Thumbnails

    /// Draws the small clocks whose look has changed, one after the other: the pane opens without waiting for them.
    func drawThumbnails() async {
        // While a picture is dragged or a slider moves, the last place is the one to draw.
        if !looks.isEmpty { try? await Task.sleep(for: .milliseconds(120)) }
        for face in Self.drawn {
            var shown = settings
            shown.face = face
            await draw(shown, as: face.rawValue, look: "\(shown.colour.rawValue) \(shown.showsDate) \(shown.showsSeconds)", art: nil)
        }
        for picture in settings.pictures {
            if smallArt[picture.id] == nil {
                let store = store
                smallArt[picture.id] = await Task.detached { store.art(for: picture, side: 600) }.value
            }
            var shown = settings
            shown.face = .picture
            shown.pictureID = picture.id
            let place = [picture.zoom, picture.x, picture.y, picture.reach].map { String(format: "%.2f", $0) }.joined(separator: " ")
            await draw(shown, as: picture.id, look: "\(picture.shape.rawValue) \(picture.hands.rawValue) \(place) \(shown.showsSeconds)", art: smallArt[picture.id])
        }
    }

    /// Nine minutes past ten, in the light, drawn again only for another look.
    private func draw(_ settings: ClockSettings, as name: String, look: String, art: ClockArt?) async {
        guard !Task.isCancelled, looks[name] != look else { return }
        let view = ClockFaceView(frame: CGRect(x: 0, y: 0, width: 160, height: 100), settings: settings, art: art)
        view.lighting = .day
        view.heldTime = Calendar.current.date(bySettingHour: 10, minute: 9, second: 36, of: Date())
        guard let image = view.picture(scale: 2) else { return }
        thumbnails[name] = image
        looks[name] = look
        await Task.yield()
    }
}

// MARK: Names

extension ClockFace {
    var name: LocalizedStringResource {
        switch self {
        case .quiet: LocalizedStringResource("Simple", bundle: .settings)
        case .wall: LocalizedStringResource("Wall clock", bundle: .settings)
        case .pilot: LocalizedStringResource("Pilot’s watch", bundle: .settings)
        case .flip: LocalizedStringResource("Flip clock", bundle: .settings)
        case .giant: LocalizedStringResource("Large figures", bundle: .settings)
        case .picture: LocalizedStringResource("My picture", bundle: .settings)
        }
    }
}

extension ClockColour {
    var name: LocalizedStringResource {
        switch self {
        case .midnight: LocalizedStringResource("Midnight blue", bundle: .settings)
        case .black: LocalizedStringResource("Black", bundle: .settings)
        case .silver: LocalizedStringResource("Silver", bundle: .settings)
        case .green: LocalizedStringResource("Green", bundle: .settings)
        case .salmon: LocalizedStringResource("Salmon", bundle: .settings)
        case .burgundy: LocalizedStringResource("Burgundy", bundle: .settings)
        }
    }
}

extension ClockGlow {
    var name: LocalizedStringResource {
        switch self {
        case .green: LocalizedStringResource("Green", bundle: .settings)
        case .blue: LocalizedStringResource("Blue", bundle: .settings)
        case .orange: LocalizedStringResource("Orange", bundle: .settings)
        }
    }
}

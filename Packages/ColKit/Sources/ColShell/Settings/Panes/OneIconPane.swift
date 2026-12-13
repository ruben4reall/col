import AppKit
import ColCore
import SwiftUI

/// Settings, One icon: the switch, the icon as it looks now, what each of its parts carries, its colours, what it does
/// under the pointer, what its panel lists, and profiles.
struct OneIconPane: View {
    @State private var isOn = Preferences.oneIconEnabled
    @State private var setup = Preferences.oneIconSetup
    @State private var size = Preferences.oneIconSize
    @State private var unfolds = Preferences.oneIconUnfolds
    @State private var replaces = Preferences.oneIconReplaces
    @State private var moments = Preferences.oneIconMoments
    @State private var profiles = Preferences.oneIconProfiles
    @State private var isNaming = false
    @State private var name = ""
    /// Moves when the panel's readings change, which live in Preferences.
    @State private var edits = 0

    var body: some View {
        PaneScaffold(pane: .oneIcon) {
            Section {
                IconToggle(symbol: "circle.dotted.circle", tint: SettingsPane.oneIcon.tint, title: "Fold your readings into one icon",
                           detail: "Battery, Wi-Fi, volume and more in a single icon of the menu bar. Point at it and it unfolds; click it and its panel opens.",
                           isOn: $isOn)
                    .onChange(of: isOn) { Preferences.oneIconEnabled = isOn }
                if isOn, ReplacedIcons.isOffered {
                    IconToggle(symbol: "eye.slash.fill", tint: .gray, title: "Take out macOS’s own icons",
                               detail: "Battery, Wi-Fi, Sound and Bluetooth leave the menu bar while this icon shows them. They come back when you turn this off or quit Col.",
                               isOn: $replaces)
                        .onChange(of: replaces) { Preferences.oneIconReplaces = replaces }
                } else if isOn {
                    IconRow(symbol: "eye.slash.fill", tint: .gray, title: Text("macOS’s own icons", bundle: .module),
                            detail: Text("Battery, Wi-Fi and Sound can leave the menu bar now: macOS has a switch for each in its settings.", bundle: .module)) {
                        Button {
                            if let url = URL(string: "x-apple.systempreferences:com.apple.ControlCenter-Settings.extension") { NSWorkspace.shared.open(url) }
                        } label: {
                            Text("Open…", bundle: .module)
                        }
                    }
                }
            }
            if isOn {
                preview
                slots
                look
                behaviour
                lists
                profileList
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: Preferences.didChange)) { _ in reload() }
    }

    private func reload() {
        if setup != Preferences.oneIconSetup { setup = Preferences.oneIconSetup }
        if isOn != Preferences.oneIconEnabled { isOn = Preferences.oneIconEnabled }
        if profiles != Preferences.oneIconProfiles { profiles = Preferences.oneIconProfiles }
    }

    private func change(_ edit: (inout OneIconSetup) -> Void) {
        edit(&setup)
        Preferences.oneIconSetup = setup
    }

    // MARK: Parts

    private var preview: some View {
        Section {
            OneIconStage(setup: setup, size: size, readings: OneIcon.shared.readings)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .padding(.vertical, 4)
                .onAppear { OneIcon.shared.isPreviewed = true }
                .onDisappear { OneIcon.shared.isPreviewed = false }
        }
    }

    private var slots: some View {
        Section {
            slot("Ring", "A line that fills, with its figure on top.", \.ring)
            slot("Centre", "The symbol or the figure in the middle.", \.centre)
            slot("Four dots", "One dot per quarter. For Bluetooth, one per device.", \.dots)
        } header: {
            Text("What it shows", bundle: .module)
        }
    }

    private func slot(_ title: LocalizedStringKey, _ detail: LocalizedStringKey, _ path: WritableKeyPath<OneIconSetup, MacReading?>) -> some View {
        Picker(selection: Binding(get: { setup[keyPath: path] }, set: { reading in change { $0.put(reading, in: path) } })) {
            Text("Nothing", bundle: .module).tag(MacReading?.none)
            Divider()
            ForEach(MacReading.allCases) { Text($0.title).tag(MacReading?.some($0)) }
        } label: {
            Text(title, bundle: .module)
            Text(detail, bundle: .module)
        }
    }

    private var look: some View {
        Section {
            LabeledContent {
                HStack(spacing: 7) {
                    ForEach(OneIconColour.allCases) { colour in
                        Swatch(colour: colour, isChosen: setup.colour == colour) { change { $0.colour = colour } }
                    }
                }
            } label: {
                Text("Ring colour", bundle: .module)
                Text(setup.colour.title)
            }
            Picker(selection: $size) {
                Text("Small", bundle: .module).tag(OneIconSize.small)
                Text("Medium", bundle: .module).tag(OneIconSize.medium)
                Text("Large", bundle: .module).tag(OneIconSize.large)
            } label: {
                Text("Icon size", bundle: .module)
            }
            .pickerStyle(.segmented)
            .onChange(of: size) { Preferences.oneIconSize = size }
            Toggle(isOn: Binding(get: { setup.showsFigure }, set: { on in change { $0.showsFigure = on } })) {
                Text("Figure on the ring", bundle: .module)
            }
            .disabled(setup.ring == nil)
            Toggle(isOn: Binding(get: { setup.showsBolt }, set: { on in change { $0.showsBolt = on } })) {
                Text("Bolt while the Mac is plugged in", bundle: .module)
            }
            .disabled(setup.ring != .battery)
        } header: {
            Text("Look", bundle: .module)
        } footer: {
            if setup.colour == .automatic {
                Text("Automatic keeps the menu bar’s own colour, and takes one when it says something: green on the adapter, yellow in Low Power Mode, red when low.", bundle: .module)
            }
        }
    }

    private var behaviour: some View {
        Section {
            Toggle(isOn: $unfolds) {
                Text("Unfold under the pointer", bundle: .module)
                Text("The icon opens into one icon per reading, and folds again when the pointer leaves.", bundle: .module)
            }
            .onChange(of: unfolds) { Preferences.oneIconUnfolds = unfolds }
            Toggle(isOn: $moments) {
                Text("Show what just changed", bundle: .module)
                Text("The volume you turn, the charger you plug in, the headphones that connect: for two seconds, in the icon.", bundle: .module)
            }
            .onChange(of: moments) { Preferences.oneIconMoments = moments }
        } header: {
            Text("Behaviour", bundle: .module)
        }
    }

    /// From left to right once unfolded, the ones that change the most on the left, as the menu bar does.
    private static let order: [MacReading] = [.network, .memory, .processor, .disk, .bluetooth, .volume, .wifi, .battery]

    private var lists: some View {
        Section {
            ForEach(MacReading.allCases) { reading in
                HStack(spacing: 12) {
                    reading.tile()
                    Text(reading.title)
                    Spacer(minLength: 12)
                    Toggle(isOn: Binding(
                        get: { setup.unfolded.contains(reading) },
                        set: { on in
                            change { setup in
                                let chosen = Set(setup.unfolded).symmetricDifference(on == setup.unfolded.contains(reading) ? [] : [reading])
                                setup.unfolded = Self.order.filter(chosen.contains)
                            }
                        }
                    )) { Text("Unfolded", bundle: .module) }
                        .disabled(!unfolds)
                    Toggle(isOn: Binding(
                        get: { Preferences.oneIconPanelShows(reading) },
                        set: { Preferences.setOneIconPanel(reading, shown: $0); edits += 1 }
                    )) { Text("In the panel", bundle: .module) }
                }
                .toggleStyle(.checkbox)
            }
        } header: {
            Text("Readings", bundle: .module)
        } footer: {
            Text("Col reads only what shows: nothing is sampled for a reading that is in neither the icon nor the open panel.", bundle: .module)
        }
        .id(edits)
    }

    private var profileList: some View {
        Section {
            ForEach(OneIconProfile.builtIn + profiles) { profile in
                HStack(spacing: 12) {
                    OneIconThumbnail(setup: profile.setup, readings: OneIcon.shared.readings)
                        .frame(width: 34, height: 26)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color(red: 0.14, green: 0.16, blue: 0.24)))
                    Text(profile.title)
                    Spacer(minLength: 12)
                    if profile.setup == setup {
                        Text("In use", bundle: .module).foregroundStyle(.secondary)
                    } else {
                        Button { change { $0 = profile.setup } } label: { Text("Use", bundle: .module) }
                    }
                    if !profile.isBuiltIn {
                        Button(role: .destructive) {
                            profiles.removeAll { $0.id == profile.id }
                            Preferences.oneIconProfiles = profiles
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(Text("Delete", bundle: .module))
                    }
                }
            }
            if isNaming {
                HStack {
                    TextField(text: $name, prompt: Text("Name", bundle: .module)) { Text("Name", bundle: .module) }
                        .labelsHidden()
                        .onSubmit(save)
                    Button(role: .cancel) { isNaming = false } label: { Text("Cancel", bundle: .module) }
                    Button(action: save) { Text("Save", bundle: .module) }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            } else {
                Button {
                    name = ""
                    isNaming = true
                } label: {
                    Text("Save the Current Icon as a Profile…", bundle: .module)
                }
                .disabled((OneIconProfile.builtIn + profiles).contains { $0.setup == setup })
            }
        } header: {
            Text("Profiles", bundle: .module)
        } footer: {
            Text("Switch from the panel, or by right-clicking the icon.", bundle: .module)
        }
    }

    private func save() {
        let name = name.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        profiles.append(OneIconProfile(name: name, setup: setup))
        Preferences.oneIconProfiles = profiles
        isNaming = false
    }
}

extension OneIconColour {
    var title: String {
        switch self {
        case .automatic: String(localized: "Automatic", bundle: .module)
        case .monochrome: String(localized: "Monochrome", bundle: .module)
        case .accent: String(localized: "The Mac’s accent colour", bundle: .module)
        case .meadow: String(localized: "Meadow", bundle: .module)
        case .ocean: String(localized: "Ocean", bundle: .module)
        case .indigo: String(localized: "Indigo", bundle: .module)
        case .violet: String(localized: "Violet", bundle: .module)
        case .rose: String(localized: "Rose", bundle: .module)
        case .sunset: String(localized: "Sunset", bundle: .module)
        case .aurora: String(localized: "Aurora", bundle: .module)
        }
    }
}

private struct Swatch: View {
    let colour: OneIconColour
    let isChosen: Bool
    let choose: () -> Void

    var body: some View {
        Button(action: choose) {
            Circle()
                .fill(fill)
                .overlay {
                    if colour == .automatic { Image(systemName: "a.circle").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white) }
                }
                .frame(width: 18, height: 18)
                .padding(2.5)
                .overlay(Circle().strokeBorder(Color.primary.opacity(isChosen ? 0.75 : 0), lineWidth: 1.5))
        }
        .buttonStyle(.plain)
        .help(Text(colour.title))
        .accessibilityLabel(Text(colour.title))
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    private var fill: AnyShapeStyle {
        switch colour {
        case .automatic: AnyShapeStyle(Color.gray.gradient)
        case .monochrome: AnyShapeStyle(LinearGradient(stops: [.init(color: .white, location: 0.5), .init(color: .black, location: 0.5)],
                                                       startPoint: .topLeading, endPoint: .bottomTrailing))
        case .accent: AnyShapeStyle(Theme.accent)
        default: AnyShapeStyle(LinearGradient(colors: colour.stops.map(\.color), startPoint: .leading, endPoint: .trailing))
        }
    }
}

/// The icon drawn by the very code that draws it in the menu bar.
struct OneIconThumbnail: View {
    let setup: OneIconSetup
    let readings: MacReadings
    var side: CGFloat = 20

    var body: some View {
        let image = OneIconDrawing.folded(OneIconComposer.face(setup, readings: readings), side: side)
        Image(nsImage: image)
            .renderingMode(image.isTemplate ? .template : .original)
            .foregroundStyle(.white)
            .environment(\.colorScheme, .dark)
            .accessibilityHidden(true)
    }
}

/// A piece of menu bar with the icon as it is now: large, then folded and unfolded at their true size.
private struct OneIconStage: View {
    let setup: OneIconSetup
    let size: OneIconSize
    let readings: MacReadings

    var body: some View {
        let segments = OneIconComposer.segments(setup.unfolded, from: readings)
        let unfolded = OneIconDrawing.unfolded(segments, face: OneIconComposer.face(setup, readings: readings), side: size.side, progress: 1, highlighted: nil)
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Spacer()
                if !segments.isEmpty {
                    Image(nsImage: unfolded)
                        .renderingMode(unfolded.isTemplate ? .template : .original)
                        .environment(\.colorScheme, .dark)
                }
                Rectangle().fill(.white.opacity(0.2)).frame(width: 1, height: 14)
                OneIconThumbnail(setup: setup, readings: readings, side: size.side)
                Text(Date(), format: .dateTime.hour().minute()).font(.system(size: 13, weight: .medium))
            }
            .padding(.horizontal, 14)
            .frame(height: 30)
            .background(.black.opacity(0.28))
            OneIconThumbnail(setup: setup, readings: readings, side: 92)
                .padding(.vertical, 18)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .background(LinearGradient(colors: [Color(red: 0.12, green: 0.16, blue: 0.34), Color(red: 0.32, green: 0.2, blue: 0.45)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(OneIconComposer.words(setup, readings: readings)))
    }
}

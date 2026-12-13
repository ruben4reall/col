import PliCore
import PliUI
import SwiftUI

/// Settings, Pli: the switch that folds the desktop like a sheet of glass as the lid closes, what folds, the way to see
/// it at once, then the glass, the lid and the shortcuts. Everything is here: Pli has no window of its own in Col.
struct PliPane: View {
    @State private var fold = PliFold.shared
    @State private var isOn = PliFold.shared.isEnabled

    var body: some View {
        PaneScaffold(pane: .pli) {
            Section {
                IconToggle(symbol: "laptopcomputer", tint: SettingsPane.pli.tint, title: "Fold the desktop when the lid closes",
                           detail: "Your desktop turns to glass and folds on the hinge, following the lid as it closes.",
                           isOn: $isOn)
                    .disabled(!PliFold.isSupported)
                    .onChange(of: isOn) { fold.setEnabled(isOn) }
                if let interface = fold.interface {
                    PliFoldsWhat(interface: interface)
                }
            } footer: {
                switch fold.status {
                case .needsNewerMacOS:
                    Text("Needs macOS 26 or later.", bundle: .module)
                case .yieldsToPli:
                    Text("The Pli app is open and folds the desktop itself. Quit it and Col takes over.", bundle: .module)
                case .off, .running:
                    if !PliFold.isSupported {
                        Text("Needs macOS 26 or later.", bundle: .module)
                    } else {
                        Text("The Pli app still exists on its own. While it is open, Col leaves the fold to it.", bundle: .module)
                    }
                }
            }
            if let interface = fold.interface {
                PliTry(interface: interface)
                PliLook(interface: interface)
                PliLid(interface: interface)
                PliShortcuts(interface: interface)
                PliFineTune(interface: interface)
            }
        }
        .onAppear { isOn = fold.isEnabled }
    }
}

/// A setting of Pli as a control's value, undoable as one step.
@MainActor
private func value<Value: Equatable>(_ path: WritableKeyPath<PliSettings, Value>, _ name: String, of interface: InterfaceModel,
                                     _ undoManager: UndoManager?) -> Binding<Value> {
    Binding(get: { interface.settings[keyPath: path] },
            set: { interface.editor.set(path, to: $0, action: name, undoManager: undoManager) })
}

/// What folds: the windows once macOS lets Col see the screen, the wallpaper until then.
private struct PliFoldsWhat: View {
    let interface: InterfaceModel

    var body: some View {
        let live = interface.live
        if interface.settings.general.rendering == .automatic {
            if live.screenCaptureAllowed {
                IconRow(symbol: "macwindow.on.rectangle", tint: .blue, title: Text("Your windows fold", bundle: .module),
                        detail: Text("The picture of your screen stays in memory while the lid moves, then it is gone.", bundle: .module)) {
                    PermissionBadge(granted: true) {}
                }
            } else {
                IconRow(symbol: "photo.fill", tint: .blue, title: Text("Your wallpaper folds", bundle: .module),
                        detail: Text("For your windows to fold too, macOS asks you to allow Screen Recording: the glass is a picture of them. It stays in memory and never leaves your Mac.", bundle: .module)) {
                    PermissionBadge(granted: false) { interface.requestScreenRecording() }
                }
                if live.permissionRequested {
                    IconRow(symbol: "arrow.clockwise", tint: .gray, title: Text("Allowed it already?", bundle: .module),
                            detail: Text("macOS may only tell Col once it has restarted.", bundle: .module)) {
                        Button { AppLanguage.relaunch() } label: { Text("Restart Col", bundle: .module) }
                    }
                }
            }
        }
    }
}

/// The MacBook whose lid is dragged, the lid's real angle, and the fold on the screen itself.
private struct PliTry: View {
    let interface: InterfaceModel

    var body: some View {
        Section {
            LidPreview(interface: interface)
                .frame(height: 210)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(LinearGradient(colors: [Color(red: 0.07, green: 0.1, blue: 0.16), Color(red: 0.14, green: 0.2, blue: 0.3)],
                                           startPoint: .top, endPoint: .bottom))
                .overlay(alignment: .topLeading) { angle.padding(12) }
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .padding(.vertical, 4)
            IconRow(symbol: "play.fill", tint: .orange, title: Text("See it on your screen", bundle: .module),
                    detail: Text("It folds, holds and unfolds, without touching the lid.", bundle: .module)) {
                Button { interface.playDemo() } label: { Text("Try It", bundle: .module) }
                    .disabled(!interface.status.canPlayDemo)
            }
        } footer: {
            Text("Drag the lid of the drawing to see the glass at any angle.", bundle: .module)
        }
    }

    /// What the sensor in the hinge reads now; nothing on a MacBook whose hinge has none, the lid's section says so.
    private var angle: some View {
        Group {
            if !interface.live.foldsWithLid {
                Text("No lid sensor", bundle: .module)
            } else if let angle = interface.live.lidAngle {
                Text("Your lid is at \(Int(angle.rounded()))°", bundle: .module)
            }
        }
        .font(.system(size: 12, weight: .medium).monospacedDigit())
        .foregroundStyle(.white.opacity(0.75))
    }
}

/// A look to start from, the three settings that matter most, and the looks kept.
private struct PliLook: View {
    let interface: InterfaceModel
    @State private var isNaming = false
    @State private var name = ""
    @Environment(\.undoManager) private var undoManager

    var body: some View {
        let state = interface.presetState
        let isBlur = interface.settings.general.rendering == .alwaysBasic
        Section {
            Picker(selection: Binding(get: { state.preset.id }, set: { choose($0) })) {
                ForEach(interface.presets.builtIns) { Text(Strings.presetName($0)).tag($0.id) }
                if !interface.presets.userPresets.isEmpty {
                    Divider()
                    ForEach(interface.presets.userPresets) { Text($0.name).tag($0.id) }
                }
            } label: {
                Text("Glass", bundle: .module)
                if state.isModified { Text("Changed since you chose it", bundle: .module) }
            }
            SettingSlider(setting: SettingsCatalog.frost, editor: interface.editor)
            SettingSlider(setting: SettingsCatalog.darkening, editor: interface.editor)
            SettingSlider(setting: SettingsCatalog.maxTilt, editor: interface.editor, disabled: isBlur)
            if isNaming {
                HStack {
                    TextField(text: $name, prompt: Text("Name", bundle: .module)) { Text("Name", bundle: .module) }
                        .labelsHidden()
                        .onSubmit(save)
                    Button(role: .cancel) { isNaming = false } label: { Text("Cancel", bundle: .module) }
                    Button(action: save) { Text("Save", bundle: .module) }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            } else if state.isModified {
                HStack {
                    Button {
                        name = ""
                        isNaming = true
                    } label: {
                        Text("Keep This Look…", bundle: .module)
                    }
                    Spacer()
                    Button { interface.resetToPreset(undoManager: undoManager) } label: { Text("Back to \(state.name)", bundle: .module) }
                }
            } else if !state.preset.isBuiltIn {
                Button(role: .destructive) { interface.deletePreset(state.preset) } label: { Text("Delete “\(state.name)”", bundle: .module) }
            }
        } header: {
            Text("Look", bundle: .module)
        }
    }

    private func choose(_ id: String) {
        guard let preset = interface.presets.preset(id: id) else { return }
        interface.choose(preset, undoManager: undoManager)
    }

    private func save() {
        let name = name.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        interface.saveAsPreset(named: name)
        isNaming = false
    }
}

/// When the desktop folds, and between which angles.
private struct PliLid: View {
    let interface: InterfaceModel
    @Environment(\.undoManager) private var undoManager

    var body: some View {
        let live = interface.live
        Section {
            Toggle(isOn: value(\.triggers.lidClose, Strings.lidClose, of: interface, undoManager)) {
                Text("Fold as the lid closes", bundle: .module)
                if !live.foldsWithLid {
                    Text("This Mac has no sensor in its hinge. The shortcuts still fold the desktop.", bundle: .module)
                } else if !live.sensorAvailable {
                    Text("The hinge of this Mac does not tell its angle: the desktop waits folded while the lid is shut, and unfolds as you open it.", bundle: .module)
                }
            }
            .disabled(!live.foldsWithLid)
            if live.sensorAvailable || !live.foldsWithLid {
                Group {
                    SettingSlider(setting: SettingsCatalog.startAngle, editor: interface.editor)
                    SettingSlider(setting: SettingsCatalog.fullyFrostedAt, editor: interface.editor)
                }
                .disabled(!live.sensorAvailable || !interface.settings.triggers.lidClose)
            }
            Toggle(isOn: value(\.triggers.unfoldOnLockScreen, Strings.unfoldOnLockScreen, of: interface, undoManager)) {
                Text("Unfold on the lock screen", bundle: .module)
                if !live.lockScreenSurfaceAvailable { Text("Unavailable on this version of macOS.", bundle: .module) }
            }
            .disabled(!live.lockScreenSurfaceAvailable)
            Picker(selection: value(\.triggers.onUnlock, Strings.onUnlock, of: interface, undoManager)) {
                ForEach(UnlockRevealMode.allCases, id: \.self) { Text(Strings.unlockModeName($0)).tag($0) }
            } label: {
                Text("Unfold the desktop after you unlock", bundle: .module)
            }
        } header: {
            Text("The lid", bundle: .module)
        }
    }
}

/// The two shortcuts, each with its switch.
private struct PliShortcuts: View {
    let interface: InterfaceModel
    @Environment(\.undoManager) private var undoManager

    var body: some View {
        let triggers = interface.settings.triggers
        Section {
            Toggle(isOn: value(\.triggers.demoEnabled, Strings.demo, of: interface, undoManager)) {
                Text("Play the fold", bundle: .module)
                Text("It folds, holds and unfolds, without touching the lid.", bundle: .module)
            }
            if triggers.demoEnabled { recorder(.demo) }
            Toggle(isOn: value(\.triggers.animatedLockEnabled, Strings.animatedLock, of: interface, undoManager)) {
                Text("Fold and lock the Mac", bundle: .module)
                if interface.live.canLockNow {
                    Text("The desktop folds, the Mac locks, and the wallpaper unfolds on the lock screen.", bundle: .module)
                } else {
                    Text("Unavailable on this version of macOS.", bundle: .module)
                }
            }
            .disabled(!interface.live.canLockNow)
            if triggers.animatedLockEnabled, interface.live.canLockNow { recorder(.animatedLock) }
        } header: {
            Text("Shortcuts", bundle: .module)
        }
    }

    private func recorder(_ action: ShortcutAction) -> some View {
        LabeledContent { ShortcutRecorderView(interface: interface, action: action) } label: { Text("Shortcut", bundle: .module) }
    }
}

/// Everything else, folded away: the material, the perspective, the motion and how it is drawn.
private struct PliFineTune: View {
    let interface: InterfaceModel
    @Environment(\.undoManager) private var undoManager

    var body: some View {
        let general = interface.settings.general
        let isBlur = general.rendering == .alwaysBasic
        Section {
            DisclosureGroup {
                ForEach(SettingsCatalog.glass.filter { ![SettingsCatalog.frost.id, SettingsCatalog.darkening.id].contains($0.id) }) { setting in
                    SettingSlider(setting: setting, editor: interface.editor, disabled: isBlur && setting.needsCapture)
                }
                TintRow(editor: interface.editor, disabled: isBlur)
                ForEach(SettingsCatalog.perspective.filter { $0.id != SettingsCatalog.maxTilt.id }) { setting in
                    SettingSlider(setting: setting, editor: interface.editor, disabled: isBlur && setting.needsCapture)
                }
            } label: {
                Text("Material and perspective", bundle: .module)
            }
            DisclosureGroup {
                Picker(selection: value(\.motion.curve, Strings.curve, of: interface, undoManager)) {
                    ForEach(FoldCurve.allCases, id: \.self) { Text(Strings.curveName($0)).tag($0) }
                } label: {
                    Text(Strings.curve)
                }
                ForEach([SettingsCatalog.startThreshold, SettingsCatalog.smoothing, SettingsCatalog.settleTime] + SettingsCatalog.timing) { setting in
                    SettingSlider(setting: setting, editor: interface.editor)
                }
            } label: {
                Text("Motion and durations", bundle: .module)
            }
            DisclosureGroup {
                Picker(selection: value(\.general.rendering, Strings.rendering, of: interface, undoManager)) {
                    Text("Glass", bundle: .module).tag(RenderingMode.automatic)
                    Text("Blur only", bundle: .module).tag(RenderingMode.alwaysBasic)
                } label: {
                    Text("Drawing", bundle: .module)
                }
                Toggle(isOn: value(\.general.lighterInLowPower, Strings.lighterInLowPower, of: interface, undoManager)) {
                    Text("Lighter in Low Power Mode", bundle: .module)
                }
                Toggle(isOn: value(\.general.followReduceMotion, Strings.followReduceMotion, of: interface, undoManager)) {
                    Text("Follow Reduce Motion", bundle: .module)
                    Text("The glass frosts without tilting.", bundle: .module)
                }
                if interface.live.cursorHidingAvailable {
                    Toggle(isOn: value(\.general.hideCursor, Strings.hideCursor, of: interface, undoManager)) {
                        Text("Hide the pointer during the fold", bundle: .module)
                    }
                }
            } label: {
                Text("Drawing and comfort", bundle: .module)
            }
        } header: {
            Text("Fine-tune", bundle: .module)
        }
    }
}

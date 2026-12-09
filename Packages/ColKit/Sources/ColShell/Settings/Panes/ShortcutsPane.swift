import SwiftUI

struct ShortcutsPane: View {
    @State private var hotKey = Preferences.hotKeyEnabled
    @State private var microphone = Preferences.microphoneHotKeyEnabled

    var body: some View {
        PaneScaffold(pane: .shortcuts) {
            Section {
                HStack(spacing: 12) {
                    IconTile(symbol: "keyboard.fill", tint: .gray)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Open or close the island", bundle: .module)
                        Text("Works in every app.", bundle: .module).font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 12)
                    KeyCaps(keys: ["⌃", "⌥", "⌘", "I"]).opacity(hotKey ? 1 : 0.4)
                    Toggle(String(), isOn: $hotKey).labelsHidden().toggleStyle(.switch)
                        .onChange(of: hotKey) { Preferences.hotKeyEnabled = hotKey }
                }
                HStack(spacing: 12) {
                    IconTile(symbol: "mic.slash.fill", tint: .red)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Mute or unmute the microphone", bundle: .module)
                        Text("Your Mac’s default microphone, while Mute the microphone is on in Live activities. Off until you turn it on.", bundle: .module)
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 12)
                    KeyCaps(keys: ["⌃", "⌥", "⌘", "M"]).opacity(microphone && Preferences.mutesMicrophone ? 1 : 0.4)
                    Toggle(String(), isOn: $microphone).labelsHidden().toggleStyle(.switch)
                        .onChange(of: microphone) { Preferences.microphoneHotKeyEnabled = microphone }
                }
                HStack(spacing: 12) {
                    IconTile(symbol: "arrow.left.arrow.right", tint: .blue)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Turn the pages", bundle: .module)
                        Text("In the island opened with the shortcut or a click. ⌘1 to ⌘9 go to a page, Esc closes it.", bundle: .module)
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 12)
                    KeyCaps(keys: ["←", "→"])
                }
            } header: {
                Text("Keyboard", bundle: .module)
            }
            Section {
                gesture("cursorarrow.rays", "Rest the pointer on the notch", "It swells, then opens. The delay is in Appearance.")
                gesture("cursorarrow.click", "Click the notch", "Opens it at once.")
                gesture("arrow.down", "Swipe down with two fingers on the notch", "Opens it at once.")
                gesture("arrow.up", "Swipe up with two fingers", "Closes it.")
                gesture("arrow.left.and.right", "Swipe sideways on the open island", "Turns the pages.")
                gesture("forward.end.alt.fill", "Swipe sideways on the closed island", "Next or previous track, while music plays.")
                gesture("doc.on.doc.fill", "Drag files onto the notch", "Puts them on the shelf, ready for AirDrop.")
                gesture("contextualmenu.and.cursorarrow", "Right-click the island", "Settings, updates and Quit.")
            } header: {
                Text("Trackpad and pointer", bundle: .module)
            } footer: {
                Text("Col only watches the pointer over the notch, never anywhere else.", bundle: .module)
            }
        }
    }

    private func gesture(_ symbol: String, _ title: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        IconRow(symbol: symbol, tint: Color(red: 0.42, green: 0.45, blue: 0.5), title: Text(title, bundle: .module), detail: Text(detail, bundle: .module)) {
            EmptyView()
        }
    }
}

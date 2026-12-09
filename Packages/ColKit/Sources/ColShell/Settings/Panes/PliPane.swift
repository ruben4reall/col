import SwiftUI

/// Settings, Pli: the switch that folds the desktop like a sheet of glass as the lid closes, what it waits for when it
/// cannot run, and the way to Pli's own settings.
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
            if fold.status == .running {
                Section {
                    IconRow(symbol: "slider.horizontal.3", tint: .gray, title: Text("Look, motion and triggers", bundle: .module),
                            detail: Text("The glass, how it follows the lid, and the shortcuts that play it or lock the Mac.", bundle: .module)) {
                        Button { fold.openSettings() } label: { Text("Pli Settings…", bundle: .module) }
                    }
                }
            }
        }
        .onAppear { isOn = fold.isEnabled }
    }
}

import ColCore
import SwiftUI

/// Settings, Live Activities, Browser: Col's extension for Zen, which shows the browser's downloads with their name,
/// their progress and the time left (docs/browser.md).
struct BrowserSection: View {
    @State private var connected = BrowserBridge.isConnected()
    @State private var failed = false
    private let hasZen = BrowserBridge.zen != nil

    var body: some View {
        Section {
            HStack(spacing: 12) {
                AppIconTile(icon: AppIcon(bundleIdentifiers: [BrowserBridge.zenBundleIdentifier], name: "Zen",
                                          symbol: "globe", tint: .orange))
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: "Zen")
                    Text("Your downloads beside the notch, with their name, progress and time left. Private windows stay out.", bundle: .module)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 12)
                if connected {
                    Button {
                        BrowserBridge.removeManifests()
                        connected = BrowserBridge.isConnected()
                    } label: { Text("Disconnect", bundle: .module) }
                } else {
                    Button { connect() } label: { Text("Connect Zen…", bundle: .module) }
                        .disabled(!hasZen || BrowserBridge.package == nil)
                }
            }
        } header: {
            Text("Browser", bundle: .module)
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                if !hasZen {
                    Text("Zen is not on this Mac.", bundle: .module)
                } else if failed {
                    Text("Col could not write the file Zen looks for.", bundle: .module)
                } else if connected {
                    Text("Zen asks before adding the extension. Removed by mistake? Add it again:", bundle: .module)
                    Button { connect() } label: { Text("Open the Extension in Zen", bundle: .module) }
                        .buttonStyle(.link)
                } else {
                    Text("Zen adds extensions from outside its catalogue once you allow it: in about:config, set xpinstall.signatures.required to false.", bundle: .module)
                }
            }
        }
        .onAppear { connected = BrowserBridge.isConnected() }
    }

    private func connect() {
        do {
            try BrowserBridge.connect()
            failed = false
        } catch {
            failed = true
        }
        connected = BrowserBridge.isConnected()
    }
}

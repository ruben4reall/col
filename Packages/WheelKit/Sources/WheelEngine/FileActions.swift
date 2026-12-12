import AppKit

/// Actions on the Actions wheel (⌥ by default). They act on the files themselves and work for any file or folder.
enum FileAction: String, CaseIterable {
    case copy
    case copyPath
    case reveal
    case terminal
    case airDrop
    case moveTo

    func perform(on urls: [URL]) {
        switch self {
        case .copy:
            let pb = NSPasteboard.general
            pb.clearContents()
            pb.writeObjects(urls as [NSURL])
            HUD.shared.flash(urls.count == 1 ? tr("\(urls[0].lastPathComponent) copied") : tr("\(urls.count) files copied"))
        case .copyPath:
            let pb = NSPasteboard.general
            pb.clearContents()
            pb.setString(urls.map(\.path).joined(separator: "\n"), forType: .string)
            HUD.shared.flash(urls.count == 1 ? tr("Path copied") : tr("\(urls.count) paths copied"))
        case .reveal:
            NSWorkspace.shared.activateFileViewerSelecting(urls)
        case .terminal:
            guard let first = urls.first else { return }
            let isDir = (try? first.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false
            let folder = isDir ? first : first.deletingLastPathComponent()
            let terminal = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal")
                ?? URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app")
            NSWorkspace.shared.open([folder], withApplicationAt: terminal, configuration: NSWorkspace.OpenConfiguration())
        case .airDrop:
            guard let service = NSSharingService(named: .sendViaAirDrop), service.canPerform(withItems: urls) else {
                HUD.shared.flash(tr("AirDrop isn’t available for these files"), isError: true)
                return
            }
            NSApp.activate(ignoringOtherApps: true)
            service.perform(withItems: urls)
        case .moveTo:
            NSApp.activate(ignoringOtherApps: true)
            let panel = NSOpenPanel()
            panel.canChooseDirectories = true
            panel.canChooseFiles = false
            panel.canCreateDirectories = true
            panel.prompt = tr("Move Here")
            panel.message = urls.count == 1 ? tr("Choose where to move \(urls[0].lastPathComponent)") : tr("Choose where to move \(urls.count) files")
            guard panel.runModal() == .OK, let dest = panel.url else { return }
            var moved: [URL] = []
            for url in urls {
                let target = dest.appendingPathComponent(url.lastPathComponent)
                do { try FileManager.default.moveItem(at: url, to: target); moved.append(target) }
                catch { HUD.shared.flash(error.localizedDescription, isError: true); return }
            }
            NSWorkspace.shared.activateFileViewerSelecting(moved)
        }
    }
}

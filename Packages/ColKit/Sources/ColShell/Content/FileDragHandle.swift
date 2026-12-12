import AppKit
import SwiftUI

/// Drags files out, all of them at once, which SwiftUI's own drag cannot: it carries a single item.
struct FileDragHandle<Content: View>: NSViewRepresentable {
    let files: [URL]
    var pictures: [URL: NSImage] = [:]
    @ViewBuilder let content: Content

    func makeNSView(context: Context) -> FileDragView {
        let view = FileDragView()
        let host = NSHostingView(rootView: AnyView(content))
        host.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(host)
        NSLayoutConstraint.activate([
            host.leadingAnchor.constraint(equalTo: view.leadingAnchor), host.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            host.topAnchor.constraint(equalTo: view.topAnchor), host.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        view.host = host
        return view
    }

    func updateNSView(_ view: FileDragView, context: Context) {
        view.files = files
        view.pictures = pictures
        view.host?.rootView = AnyView(content)
    }
}

final class FileDragView: NSView, NSDraggingSource {
    var files: [URL] = []
    var pictures: [URL: NSImage] = [:]
    var host: NSHostingView<AnyView>?
    private var pressed: NSPoint?

    /// The press is for dragging, whatever is drawn inside.
    override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    override func mouseDown(with event: NSEvent) { pressed = event.locationInWindow }

    override func mouseUp(with event: NSEvent) {
        pressed = nil
        if event.clickCount == 2 { files.prefix(8).forEach { NSWorkspace.shared.open($0) } }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = pressed, !files.isEmpty,
              hypot(event.locationInWindow.x - start.x, event.locationInWindow.y - start.y) > 3 else { return }
        pressed = nil
        let place = convert(event.locationInWindow, from: nil)
        let items = files.enumerated().map { index, file in
            let item = NSDraggingItem(pasteboardWriter: file as NSURL)
            let image = pictures[file] ?? NSWorkspace.shared.icon(forFile: file.path)
            let scale = min(64 / max(image.size.width, 1), 64 / max(image.size.height, 1))
            let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            let offset = CGFloat(min(index, 4)) * 5
            item.setDraggingFrame(CGRect(x: place.x - size.width / 2 + offset, y: place.y - size.height / 2 - offset, width: size.width, height: size.height),
                                  contents: image)
            return item
        }
        beginDraggingSession(with: items, event: event, source: self)
    }

    /// The Finder moves or copies it as it would from one of its own windows; an app takes a copy.
    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? [.copy, .link, .generic, .move] : [.copy, .generic]
    }
}

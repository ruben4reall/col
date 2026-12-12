import AppKit
import QuickLookThumbnailing
import SwiftUI

/// Files kept in sight: each in a small window of its own, above the others, to look at while working or to drag on.
@MainActor
final class FloatingFiles {
    static let shared = FloatingFiles()

    private var panels: [NSPanel] = []

    func show(_ files: [URL]) {
        // A dozen at once is a mistake, not a wish.
        for (index, file) in files.prefix(8).enumerated() { show(file, step: index) }
    }

    private func show(_ file: URL, step: Int) {
        let request = QLThumbnailGenerator.Request(fileAt: file, size: CGSize(width: 900, height: 900), scale: 2, representationTypes: [.thumbnail, .icon])
        QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { [weak self] representation, _ in
            let image = representation?.nsImage
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.open(file, image: image ?? NSWorkspace.shared.icon(forFile: file.path), step: step) }
            }
        }
    }

    /// The window has the picture's own shape, at most 320 points on its longest side.
    static func size(for image: CGSize) -> CGSize {
        guard image.width > 0, image.height > 0 else { return CGSize(width: 200, height: 200) }
        let scale = min(320 / image.width, 320 / image.height, 1)
        return CGSize(width: max(96, (image.width * scale).rounded()), height: max(72, (image.height * scale).rounded()))
    }

    private func open(_ file: URL, image: NSImage, step: Int) {
        let size = Self.size(for: image.size)
        let panel = NSPanel(contentRect: CGRect(origin: .zero, size: size), styleMask: [.borderless, .resizable, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = true
        panel.contentAspectRatio = size
        panel.minSize = CGSize(width: size.width / 2.5, height: size.height / 2.5)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.title = file.lastPathComponent
        panel.contentView = NSHostingView(rootView: FloatingFileView(file: file, image: image) { [weak self, weak panel] in
            guard let panel else { return }
            self?.close(panel)
        })
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        var origin = CGPoint(x: mouse.x - size.width / 2 + CGFloat(step) * 24, y: mouse.y - size.height / 2 - CGFloat(step) * 24)
        if let visible = screen?.visibleFrame.insetBy(dx: 12, dy: 12) {
            origin.x = min(max(origin.x, visible.minX), visible.maxX - size.width)
            origin.y = min(max(origin.y, visible.minY), visible.maxY - size.height)
        }
        panel.setFrameOrigin(origin)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.18
            panel.animator().alphaValue = 1
        }
        panels.append(panel)
    }

    private func close(_ panel: NSPanel) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.14
            panel.animator().alphaValue = 0
        }
        panels.removeAll { $0 === panel }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) { MainActor.assumeIsolated { panel.close() } }
    }
}

private struct FloatingFileView: View {
    let file: URL
    let image: NSImage
    let close: () -> Void
    @State private var hovering = false
    @AccessibilityFocusState private var focused: Bool

    var body: some View {
        Image(nsImage: image)
            .resizable()
            .aspectRatio(contentMode: .fill)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.white.opacity(0.18), lineWidth: 0.5))
            .overlay(alignment: .topLeading) {
                Button(action: close) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(.black.opacity(0.6)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Close", bundle: .module))
                .padding(7)
                .opacity(hovering ? 1 : 0)
            }
            .overlay(alignment: .bottomTrailing) {
                // The window moves by its picture; this corner takes the file itself.
                FileDragHandle(files: [file]) {
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(.black.opacity(0.6)))
                }
                .fixedSize()
                .help(Text("Drag the file from here", bundle: .module))
                .padding(7)
                .opacity(hovering ? 1 : 0)
            }
            .onHover { over in withAnimation(.easeOut(duration: 0.15)) { hovering = over } }
            .onTapGesture(count: 2) { NSWorkspace.shared.open(file) }
            .contextMenu {
                Button { NSWorkspace.shared.open(file) } label: { Text("Open", bundle: .module) }
                Button { NSWorkspace.shared.activateFileViewerSelecting([file]) } label: { Text("Show in Finder", bundle: .module) }
                Divider()
                Button(action: close) { Text("Close", bundle: .module) }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(verbatim: file.lastPathComponent))
    }
}

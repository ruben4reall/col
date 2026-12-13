import AppKit

/// Moving a line on the Edit PDF canvas: the handle beside the selected line, dragging it (or the selected line itself),
/// the arrow keys, and the text following the pointer. The offset is kept by the session (`setOffset`), in page points.
extension PDFEditCanvas {
    /// A line being dragged.
    struct LineDrag {
        let id: PDFLineID
        /// Where the press was, view space.
        let start: CGPoint
        /// The line's offset when the drag began, page space.
        let offset: CGVector
        /// The handle was pressed (a press on the line itself starts editing when it isn't dragged).
        let fromHandle: Bool
        var moved = false
        /// Where the line is now: its offset, page space.
        var now: CGVector
        /// Held level: how far off its own baseline (page points; 0 on it).
        var level: CGFloat?
        /// Where the handle was when the drag began.
        var handle: CGPoint = .zero
        var clickCount = 1
    }

    /// The pointer moves this far before a press becomes a drag.
    static let dragThreshold: CGFloat = 3
    /// Closer than this (view points) to the level it was on, or to its own baseline, a line dragged sideways stays on it.
    static let levelSnap: CGFloat = 4

    /// The line the handle belongs to: the one being typed in, or the selected one.
    var movableLine: PDFLineID? {
        guard mode == .editText else { return nil }
        if let ed = editor { return ed.lineID }
        guard case .line(let id)? = selection, id.page == page, availability(id).isEditable, session.info(id)?.isDeleted == false else { return nil }
        return id
    }

    // MARK: Directions

    /// A vector as shown (right and down, in page points) in page space, and back.
    func pageVector(shown v: CGVector) -> CGVector {
        let a = pagePoint(.zero), b = pagePoint(CGPoint(x: v.dx * zoom, y: v.dy * zoom))
        return CGVector(dx: b.x - a.x, dy: b.y - a.y)
    }

    func shownVector(page v: CGVector) -> CGVector {
        let a = viewPoint(.zero), b = viewPoint(CGPoint(x: v.dx, y: v.dy))
        return CGVector(dx: (b.x - a.x) / zoom, dy: (b.y - a.y) / zoom)
    }

    // MARK: The handle

    /// Places the handle beside its line: before its start, else after its end, above or below it, wherever it covers no
    /// other text. Hidden while the line is out of sight.
    func layoutMoveHandle() {
        if let d = lineDrag, d.moved { moveHandle?.isHidden = !d.fromHandle; return }
        guard let id = movableLine else { moveHandle?.isHidden = true; return }
        let q: [CGPoint]
        if let ed = editor { q = editorQuad(ed, grow: 2) } else { q = viewQuad(currentQuad(.line(id)), grow: 2) }
        guard q.count == 4, let c = handleCentre(q, id) else { moveHandle?.isHidden = true; return }
        let h = moveHandle ?? PDFEditMoveHandle(canvas: self)
        if h.superview == nil { addSubview(h) }
        moveHandle = h
        h.frame = CGRect(x: c.x - PDFEditMoveHandle.hit / 2, y: c.y - PDFEditMoveHandle.hit / 2, width: PDFEditMoveHandle.hit, height: PDFEditMoveHandle.hit)
        h.isHidden = false
    }

    private func handleCentre(_ q: [CGPoint], _ id: PDFLineID) -> CGPoint? {
        func mid(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
        func unit(_ a: CGPoint, _ b: CGPoint) -> CGVector {
            let l = hypot(b.x - a.x, b.y - a.y)
            return l > 0.01 ? CGVector(dx: (b.x - a.x) / l, dy: (b.y - a.y) / l) : CGVector(dx: 1, dy: 0)
        }
        func point(_ p: CGPoint, _ u: CGVector, _ d: CGFloat) -> CGPoint { CGPoint(x: p.x + u.dx * d, y: p.y + u.dy * d) }
        let seen = visibleRect.isEmpty ? bounds : visibleRect
        guard Self.bounds(q).intersects(seen) else { return nil }
        let r = PDFEditMoveHandle.size / 2
        let room = seen.insetBy(dx: r + 1, dy: r + 1)
        let along = unit(mid(q[0], q[3]), mid(q[1], q[2])), up = unit(mid(q[0], q[1]), mid(q[2], q[3]))
        let start = mid(q[0], q[3]), end = mid(q[1], q[2])
        // Above and below: at the start of the line, or of what's in sight of it.
        let length = hypot(end.x - start.x, end.y - start.y)
        func inSight(_ p: CGPoint) -> CGPoint? {
            for k in 0...8 {
                let c = point(p, along, max(0, length - 2 * r) * CGFloat(k) / 8)
                if room.contains(c) { return c }
            }
            return nil
        }
        let top = point(point(q[3], along, r), up, r + 3), bottom = point(point(q[0], along, r), up, -(r + 3))
        // Clear of the change bar before the line, and of the warning sign after it.
        let places = [point(start, along, -24), point(end, along, 34), inSight(top), inSight(bottom)].compactMap { $0 }.filter(room.contains)
        let others = otherText(than: id)
        func covers(_ c: CGPoint) -> Bool {
            let disc = CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r).insetBy(dx: 1, dy: 1)
            return others.contains { $0.intersects(disc) }
        }
        return places.first { !covers($0) } ?? places.first
    }

    /// Where the page's other text is, view space (added text too).
    func otherText(than id: PDFLineID) -> [CGRect] {
        lines().compactMap { l in
            let o = PDFLineID(page: page, line: l.index)
            guard o != id, !l.hidden else { return nil }
            let b = Self.bounds(viewQuad(currentQuad(.line(o))))
            return b.isNull || b.width < 0.5 ? nil : b
        } + addedOnPage.map { Self.bounds(viewQuad($0.quad)) }
    }

    // MARK: Dragging

    /// A press on the handle: typing is applied first, and the line is selected.
    func handlePressed(at p: CGPoint) {
        guard let id = movableLine else { return }
        if editor != nil, !commitEditing() { return }
        guard session.info(id)?.isDeleted == false else { layoutMoveHandle(); return }
        window?.makeFirstResponder(self)
        if selection != .line(id) { select(.line(id)) }
        beginLineDrag(id, at: p, fromHandle: true)
    }

    func beginLineDrag(_ id: PDFLineID, at p: CGPoint, fromHandle: Bool, clickCount: Int = 1) {
        if lineDrag != nil { cancelLineDrag() }
        let o = session.offset(of: id)
        lineDrag = LineDrag(id: id, start: p, offset: o, fromHandle: fromHandle, now: o,
                            handle: moveHandle.map { CGPoint(x: $0.frame.midX, y: $0.frame.midY) } ?? p, clickCount: clickCount)
    }

    /// The line follows the pointer. ⇧ keeps it to one axis.
    func dragLine(to p: CGPoint, straight: Bool = false) {
        guard var d = lineDrag else { return }
        var v = CGVector(dx: p.x - d.start.x, dy: p.y - d.start.y)
        if !d.moved {
            guard hypot(v.dx, v.dy) >= Self.dragThreshold else { return }
            d.moved = true
            NSCursor.closedHand.push()
            // Behind the moving text the page is drawn without the line.
            showDocument(session.previewDocument(blanking: d.id) ?? session.candidateDocument)
            callout?.removeFromSuperview()
            callout = nil
            moveHandle?.isHidden = !d.fromHandle
        }
        if straight { if abs(v.dx) >= abs(v.dy) { v.dy = 0 } else { v.dx = 0 } }
        let page = pageVector(shown: CGVector(dx: v.dx / zoom, dy: v.dy / zoom))
        var to = CGVector(dx: d.offset.dx + page.dx, dy: d.offset.dy + page.dy)
        let held = d.level != nil
        d.level = nil
        if !straight, let dir = session.line(d.id)?.direction {
            // Along its baseline and off it: dragged sideways, it stays level, where it was or on its own baseline.
            func off(_ v: CGVector) -> CGFloat { -v.dx * dir.dy + v.dy * dir.dx }
            let along = to.dx * dir.dx + to.dy * dir.dy
            let sideways = abs(page.dx * dir.dx + page.dy * dir.dy) > abs(off(page))
            if sideways, let level = [off(d.offset), 0].first(where: { abs(off(to) - $0) * zoom < Self.levelSnap }) {
                to = CGVector(dx: along * dir.dx - level * dir.dy, dy: along * dir.dy + level * dir.dx)
                d.level = level
            }
        }
        d.now = session.clampedOffset(to, for: d.id)
        let before = lineDrag.flatMap(dragRect)
        lineDrag = d
        if let h = moveHandle, d.fromHandle {
            let by = shownVector(page: CGVector(dx: d.now.dx - d.offset.dx, dy: d.now.dy - d.offset.dy))
            h.setFrameOrigin(CGPoint(x: d.handle.x + by.dx * zoom - h.frame.width / 2, y: d.handle.y + by.dy * zoom - h.frame.height / 2))
        }
        if held || d.level != nil { needsDisplay = true }
        for r in [before, dragRect(d)].compactMap({ $0 }) { setNeedsDisplay(r) }
    }

    /// Ends the drag: the line stays where it is now, as one undo step. A press that didn't move starts editing (on
    /// the line) or leaves it selected (on the handle).
    func endLineDrag(at p: CGPoint) {
        guard let d = lineDrag else { return }
        lineDrag = nil
        if d.moved {
            NSCursor.pop()
            _ = delegate?.canvas(self, perform: tr("Couldn’t move the text")) { try session.setOffset(d.now, for: d.id, scope: moveScope(d.id)) }
            sessionChanged()
            select(.line(d.id))
        } else if !d.fromHandle {
            beginEditing(.line(d.id), caretAt: p, clickCount: d.clickCount)
        } else {
            layoutMoveHandle()
        }
    }

    /// Esc while dragging (or anything else that gets in the way of it): back where it was.
    func cancelLineDrag() {
        guard dropLineDrag() else { return }
        sessionChanged()
    }

    /// Forgets the drag. True when the line was being dragged.
    @discardableResult
    func dropLineDrag() -> Bool {
        guard let d = lineDrag else { return false }
        lineDrag = nil
        if d.moved { NSCursor.pop() }
        return d.moved
    }

    /// All Pages or Only This Page as chosen before the first change; after that the line's own.
    private func moveScope(_ id: PDFLineID) -> PDFEditScope? { session.info(id)?.isEdited == true ? nil : pendingScope[id] }

    /// The line's outline where it is being dragged, page space.
    func draggedQuad(_ d: LineDrag) -> [CGPoint] {
        let by = CGVector(dx: d.now.dx - d.offset.dx, dy: d.now.dy - d.offset.dy)
        return currentQuad(.line(d.id)).map { CGPoint(x: $0.x + by.dx, y: $0.y + by.dy) }
    }

    private func dragRect(_ d: LineDrag) -> CGRect? {
        let b = Self.bounds(viewQuad(draggedQuad(d), grow: 14))
        return b.isNull ? nil : b
    }

    /// The line as it is dragged: its words in its own font, size and colour, as wide as they are, with its outline.
    func drawLineDrag() {
        guard let d = lineDrag, d.moved, let info = session.info(d.id), let ctx = NSGraphicsContext.current?.cgContext else { return }
        let q = draggedQuad(d)
        guard q.count == 4 else { return }
        if d.level != nil {
            // The level it's held on.
            let dir = info.direction
            let at = CGPoint(x: info.origin.x + d.now.dx - d.offset.dx, y: info.origin.y + d.now.dy - d.offset.dy)
            let a = viewPoint(CGPoint(x: at.x - dir.dx * 5000, y: at.y - dir.dy * 5000))
            let b = viewPoint(CGPoint(x: at.x + dir.dx * 5000, y: at.y + dir.dy * 5000))
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(rect: pageFrame).addClip()
            let p = NSBezierPath()
            p.move(to: a); p.line(to: b)
            p.lineWidth = 1
            PDFEditPaint.accent.withAlphaComponent(0.45).setStroke()
            p.stroke()
            NSGraphicsContext.restoreGraphicsState()
        }
        let text = String(info.text.reversed().drop(while: { $0 == " " }).reversed())
        let base = session.editorFont(d.id).font
        let font = CTFontCreateCopyWithAttributes(base as CTFont, base.pointSize * zoom, nil, nil)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
            .font: font as NSFont, .foregroundColor: NSColor(cgColor: info.color) ?? .black]))
        let width = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        let v = viewQuad(q)
        let wide = hypot(v[1].x - v[0].x, v[1].y - v[0].y)
        let o = viewPoint(CGPoint(x: info.origin.x + d.now.dx - d.offset.dx, y: info.origin.y + d.now.dy - d.offset.dy))
        ctx.saveGState()
        ctx.clip(to: pageFrame)
        ctx.translateBy(x: o.x, y: o.y)
        ctx.rotate(by: screenAngle(q) * .pi / 180)
        if width > 0.1, wide > 0.1 { ctx.scaleBy(x: min(2, max(0.5, wide / width)), y: 1) }
        ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        ctx.textPosition = .zero
        CTLineDraw(line, ctx)
        ctx.restoreGState()
        let outline = viewQuad(q, grow: 2)
        let p = NSBezierPath()
        p.move(to: outline[0]); outline.dropFirst().forEach { p.line(to: $0) }; p.close()
        p.lineWidth = 1.5
        p.lineJoinStyle = .round
        PDFEditPaint.accent.setStroke()
        p.stroke()
    }

    // MARK: Nudging

    /// Moves the selected line or added text by `v` (as shown: right and down, page points). Presses within a second of
    /// one another are one undo step.
    func nudge(_ v: CGVector) {
        switch selection {
        case .line(let id)?:
            guard availability(id).isEditable, session.info(id)?.isDeleted == false else { NSSound.beep(); return }
            let o = shownVector(page: session.offset(of: id))
            moveLine(id, toShown: CGVector(dx: o.dx + v.dx, dy: o.dy + v.dy))
        case .added(let id)?:
            guard let a = session.addedTexts.first(where: { $0.id == id }) else { return }
            let by = pageVector(shown: v)
            _ = delegate?.canvas(self, perform: tr("Couldn’t move the text"), merging: nudgeKey("\(id)")) {
                try session.updateAddedText(id, origin: CGPoint(x: a.origin.x + by.dx, y: a.origin.y + by.dy))
            }
        case nil:
            NSSound.beep()
        }
    }

    /// Moves a line so that it is `v` (as shown) from where its text would be.
    func moveLine(_ id: PDFLineID, toShown v: CGVector) {
        let to = pageVector(shown: v)
        _ = delegate?.canvas(self, perform: tr("Couldn’t move the text"), merging: nudgeKey("\(id)")) {
            try session.setOffset(to, for: id, scope: moveScope(id))
        }
    }

    /// One key for a burst of nudges of the same thing.
    private func nudgeKey(_ what: String) -> String {
        let now = ProcessInfo.processInfo.systemUptime
        if what != lastNudge.what || now - lastNudge.time > 1 { lastNudge.burst += 1 }
        lastNudge.what = what
        lastNudge.time = now
        return "nudge \(what) \(lastNudge.burst)"
    }

    /// An arrow key as a direction on screen, 1 point (⇧: 10).
    static func nudgeVector(keyCode: UInt16, large: Bool) -> CGVector? {
        let s: CGFloat = large ? 10 : 1
        switch keyCode {
        case 123: return CGVector(dx: -s, dy: 0)
        case 124: return CGVector(dx: s, dy: 0)
        case 125: return CGVector(dx: 0, dy: s)
        case 126: return CGVector(dx: 0, dy: -s)
        default: return nil
        }
    }
}

/// The round grip beside the selected line: drag it to move the line; a click selects the line for the arrow keys.
final class PDFEditMoveHandle: NSView {
    /// The grip as drawn, and the area that takes the pointer.
    static let size: CGFloat = 22
    static let hit: CGFloat = 28
    private weak var canvas: PDFEditCanvas?
    private var hovering = false { didSet { if hovering != oldValue { needsDisplay = true } } }
    private(set) var pressed = false { didSet { if pressed != oldValue { needsDisplay = true } } }

    init(canvas: PDFEditCanvas) {
        self.canvas = canvas
        super.init(frame: CGRect(x: 0, y: 0, width: Self.hit, height: Self.hit))
        toolTip = tr("Drag to move. Arrow keys nudge it.")
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(tr("Move text"))
        setAccessibilityHelp(tr("Drag to move the text, or press it and use the arrow keys."))
        let moves: [(String, CGVector)] = [(tr("Move Left"), CGVector(dx: -1, dy: 0)), (tr("Move Right"), CGVector(dx: 1, dy: 0)),
                                           (tr("Move Up"), CGVector(dx: 0, dy: -1)), (tr("Move Down"), CGVector(dx: 0, dy: 1))]
        setAccessibilityCustomActions(moves.map { name, v in
            NSAccessibilityCustomAction(name: name) { [weak self] in
                guard let self, self.accessibilityPerformPress() else { return false }
                self.canvas?.nudge(v)
                return true
            }
        })
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard !isHidden, let superview else { return nil }
        let p = convert(point, from: superview)
        let d = hypot(p.x - bounds.midX, p.y - bounds.midY)
        guard d <= Self.hit / 2 else { return nil }
        // The room around the grip gives way to text it lies over.
        if d > Self.size / 2, let canvas, let id = canvas.movableLine, canvas.otherText(than: id).contains(where: { $0.contains(point) }) { return nil }
        return self
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self, userInfo: nil))
    }

    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }

    private func point(_ event: NSEvent) -> CGPoint { canvas?.convert(event.locationInWindow, from: nil) ?? .zero }

    override func mouseDown(with event: NSEvent) {
        pressed = true
        canvas?.handlePressed(at: point(event))
    }

    override func mouseDragged(with event: NSEvent) { canvas?.dragLine(to: point(event), straight: event.modifierFlags.contains(.shift)) }

    override func mouseUp(with event: NSEvent) {
        pressed = false
        canvas?.endLineDrag(at: point(event))
    }

    override func accessibilityPerformPress() -> Bool {
        guard let canvas, canvas.movableLine != nil else { return false }
        canvas.handlePressed(at: CGPoint(x: frame.midX, y: frame.midY))
        canvas.endLineDrag(at: CGPoint(x: frame.midX, y: frame.midY))
        return true
    }

    override func draw(_ dirtyRect: NSRect) {
        // On white paper in both appearances, like every mark on the page.
        PDFEditPaint.paperAppearance.performAsCurrentDrawingAppearance {
            let r = CGRect(x: bounds.midX - Self.size / 2, y: bounds.midY - Self.size / 2, width: Self.size, height: Self.size)
            let accent = PDFEditPaint.accent
            NSGraphicsContext.saveGraphicsState()
            let s = NSShadow()
            s.shadowColor = NSColor.black.withAlphaComponent(0.22)
            s.shadowBlurRadius = 2.5
            s.shadowOffset = CGSize(width: 0, height: -0.5)
            s.set()
            (pressed ? accent : NSColor.white).setFill()
            NSBezierPath(ovalIn: r).fill()
            NSGraphicsContext.restoreGraphicsState()
            if hovering && !pressed {
                accent.withAlphaComponent(0.12).setFill()
                NSBezierPath(ovalIn: r).fill()
            }
            let ring = NSBezierPath(ovalIn: r.insetBy(dx: 0.5, dy: 0.5))
            ring.lineWidth = 1
            accent.withAlphaComponent(pressed ? 1 : 0.6).setStroke()
            ring.stroke()
            guard let symbol = NSImage(systemSymbolName: "arrow.up.and.down.and.arrow.left.and.right", accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: 11, weight: .semibold)) else { return }
            let tint: NSColor = pressed ? .white : accent
            let image = NSImage(size: symbol.size, flipped: false) { b in
                symbol.draw(in: b)
                tint.set()
                b.fill(using: .sourceAtop)
                return true
            }
            image.draw(in: CGRect(x: r.midX - symbol.size.width / 2, y: r.midY - symbol.size.height / 2, width: symbol.size.width, height: symbol.size.height))
        }
    }
}

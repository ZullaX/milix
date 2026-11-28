import AppKit

final class TerminalDragHeader: NSStackView, NSDraggingSource {
    static let terminalType = NSPasteboard.PasteboardType("com.gexperts.tilix.terminal-uuid")
    weak var terminal: TerminalViewController?
    var onRename: (() -> Void)?
    var onMiddleClick: (() -> Void)?
    private var start: NSPoint?
    private var cancelMonitor: Any?
    private var canceled = false
    private var preview: SessionDragPreview?

    deinit { if let cancelMonitor { NSEvent.removeMonitor(cancelMonitor) } }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard !isHidden, bounds.contains(convert(point, from: superview)) else { return nil }
        if let button = super.hitTest(point) as? NSButton { return button }
        return self
    }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 { start = nil; onRename?() }
        else { start = event.locationInWindow }
    }
    override func mouseUp(with event: NSEvent) { start = nil }

    override func otherMouseDown(with event: NSEvent) {
        if event.buttonNumber == 2 { onMiddleClick?() }
        else { super.otherMouseDown(with: event) }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start, let terminal else { return }
        let point = event.locationInWindow
        guard hypot(point.x - start.x, point.y - start.y) >= 4 else { return }
        self.start = nil
        let paste = NSPasteboardItem()
        paste.setString(terminal.uuid, forType: Self.terminalType)
        let item = NSDraggingItem(pasteboardWriter: paste)
        let local = convert(point, from: nil)
        let placeholder = NSImage(size: NSSize(width: 1, height: 1))
        item.setDraggingFrame(NSRect(x: local.x, y: local.y, width: 1, height: 1), contents: placeholder)
        preview = SessionDragPreview(content: terminal.view, title: terminal.terminalTitle)
        if let window { preview?.follow(window.convertPoint(toScreen: point)) }
        canceled = false
        cancelMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 { self?.canceled = true }
            return event
        }
        beginDraggingSession(with: [item], event: event, source: self).animatesToStartingPositionsOnCancelOrFail = false
    }

    func draggingSession(_ session: NSDraggingSession, movedTo screenPoint: NSPoint) {
        preview?.follow(screenPoint)
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        preview?.hide()
        preview = nil
        if let cancelMonitor { NSEvent.removeMonitor(cancelMonitor) }
        cancelMonitor = nil
        guard operation.isEmpty, !canceled, !(NSApp.currentEvent?.type == .keyDown && NSApp.currentEvent?.keyCode == 53),
              let terminal, let source = terminal.delegate as? SessionController else { return }
        source.detachTerminal(terminal, at: screenPoint)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .withinApplication ? .move : []
    }
}

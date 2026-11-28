import AppKit

struct SessionListItem: Equatable {
    let uuid: String
    let name: String
    let notifications: [String]
    let hasNewOutput: Bool

    var notificationLabel: String { notifications.isEmpty ? "" : " (\(notifications.count))" }
    var notificationDetails: String { notifications.joined(separator: "\n\n") }
}

final class SessionTabBarView: NSView {
    private let scroll = NSScrollView()
    private let stack = NSStackView(frame: NSRect(x: 0, y: 0, width: 800, height: 34))
    private var entries: [SessionListItem] = []
    private var selected: String?
    private var draggingUUID: String?
    private let marker = InsertMarker()

    private final class InsertMarker: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func draw(_ dirtyRect: NSRect) {
            NSColor.controlAccentColor.setFill()
            bounds.fill()
        }
    }
    var prepareDrag: ((String) -> LiveSessionDragWindow?)?
    var stripAtPoint: ((NSPoint) -> SessionTabBarView?)?
    var onSelect: ((String) -> Void)?
    var onClose: ((String) -> Void)?
    var middleClickCloses = false
    var vertical = false {
        didSet {
            stack.orientation = vertical ? .vertical : .horizontal
            scroll.hasHorizontalScroller = !vertical
            scroll.hasVerticalScroller = vertical
            needsLayout = true
        }
    }

    var onSessionDrop: ((String, SessionTabBarView, String?) -> Bool)?
    var onTerminalDrop: ((TerminalViewController, String) -> Bool)?
    var onRename: ((String) -> Void)?
    var onDetach: ((String, NSPoint) -> Void)?

    private final class Tab: NSButton {
        var onMiddleClick: (() -> Void)?
        weak var bar: SessionTabBarView?
        var uuid = ""
        private var origin: NSPoint?
        private var preview: LiveSessionDragWindow?
        private var dragging = false
        private var escapeMonitor: Any?
        private weak var destination: SessionTabBarView?

        deinit {
            if let escapeMonitor { NSEvent.removeMonitor(escapeMonitor) }
        }

        override func otherMouseDown(with event: NSEvent) {
            if event.buttonNumber == 2 { onMiddleClick?() } else { super.otherMouseDown(with: event) }
        }

        override func mouseDown(with event: NSEvent) {
            if event.clickCount == 2 {
                bar?.onRename?(uuid)
                return
            }
            origin = event.locationInWindow
        }

        override func mouseDragged(with event: NSEvent) {
            guard let origin, let window, let bar else { return }
            if !dragging {
                guard hypot(event.locationInWindow.x - origin.x, event.locationInWindow.y - origin.y) >= 4 else { return }
                dragging = true
                escapeMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                    guard event.keyCode == 53, let self else { return event }
                    finishTracking()
                    return nil
                }
                preview = bar.prepareDrag?(uuid)
                bar.markDragging(uuid)
            }
            updateTracking(at: window.convertPoint(toScreen: event.locationInWindow))
        }

        override func mouseUp(with event: NSEvent) {
            guard origin != nil else { return }
            if !dragging {
                origin = nil
                if bounds.contains(convert(event.locationInWindow, from: nil)) { performClick(nil) }
                return
            }
            let point = window?.convertPoint(toScreen: event.locationInWindow) ?? NSEvent.mouseLocation
            let source = bar
            let target = source?.stripAtPoint?(point)
            let slot = target?.screenInsertion(at: point)?.before
            finishTracking()
            guard let source else { return }
            if let target { _ = target.onSessionDrop?(uuid, source, slot) }
            else { source.onDetach?(uuid, point) }
        }

        private func updateTracking(at point: NSPoint) {
            guard let bar else { return }
            let target = bar.stripAtPoint?(point)
            if destination !== target { destination?.marker.isHidden = true }
            destination = target
            if let target, let slot = target.screenInsertion(at: point) {
                target.showMarker(at: slot.marker)
                preview?.hide()
            } else {
                preview?.follow(point)
            }
        }

        private func finishTracking() {
            origin = nil
            dragging = false
            if let escapeMonitor {
                NSEvent.removeMonitor(escapeMonitor)
                self.escapeMonitor = nil
            }
            preview?.hide()
            preview = nil
            destination?.marker.isHidden = true
            destination = nil
            bar?.markDragging(nil)
        }

    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { draggingUpdated(sender) }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        if sender.draggingSource is SessionListDragSource, onSessionDrop != nil {
            if let slot = insertion(at: sender.draggingLocation) { showMarker(at: slot.marker) }
            return .move
        }
        marker.isHidden = true
        if sender.draggingSource is TerminalDragHeader, target(at: sender.draggingLocation) != nil { return .move }
        return []
    }

    override func draggingExited(_ sender: NSDraggingInfo?) { marker.isHidden = true }
    override func concludeDragOperation(_ sender: NSDraggingInfo?) { marker.isHidden = true }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        marker.isHidden = true
        if let source = sender.draggingSource as? SessionListDragSource, let bar = source.dragTabs,
           let uuid = sender.draggingPasteboard.string(forType: SessionDragCoordinator.sessionType) {
            return onSessionDrop?(uuid, bar, insertion(at: sender.draggingLocation)?.before) ?? false
        }
        if let source = sender.draggingSource as? TerminalDragHeader, let terminal = source.terminal,
           let target = target(at: sender.draggingLocation) {
            return onTerminalDrop?(terminal, target) ?? false
        }
        return false
    }

    private func markDragging(_ id: String?) {
        draggingUUID = id
        for tab in stack.arrangedSubviews.compactMap({ $0 as? Tab }) { tab.alphaValue = tab.uuid == id ? 0.35 : 1 }
    }

    func insertion(at windowPoint: NSPoint) -> (before: String?, marker: NSRect)? {
        let point = stack.convert(windowPoint, from: nil)
        let tabs = stack.arrangedSubviews.compactMap { $0 as? Tab }
        guard let last = tabs.last else { return nil }
        // NSStackView lays out the vertical list from top to bottom on both flipped and unflipped views.
        let topDown = stack.isFlipped
        let next = tabs.first {
            if !vertical { return point.x < $0.frame.midX }
            return topDown ? point.y < $0.frame.midY : point.y > $0.frame.midY
        }
        let edge = (next ?? last).frame
        let gap = stack.spacing / 2
        let rect: NSRect
        if vertical {
            let leading = topDown ? edge.minY - gap : edge.maxY + gap
            let trailing = topDown ? edge.maxY + gap : edge.minY - gap
            rect = NSRect(x: edge.minX, y: (next == nil ? trailing : leading) - 1, width: edge.width, height: 2)
        } else {
            rect = NSRect(x: (next == nil ? edge.maxX + gap : edge.minX - gap) - 1,
                          y: edge.minY, width: 2, height: edge.height)
        }
        return (next?.uuid, convert(rect, from: stack).intersection(bounds))
    }

    private func screenInsertion(at point: NSPoint) -> (before: String?, marker: NSRect)? {
        guard let window else { return nil }
        return insertion(at: window.convertPoint(fromScreen: point))
    }

    private func showMarker(at frame: NSRect) {
        marker.frame = frame
        marker.isHidden = frame.isEmpty
    }

    private func target(at windowPoint: NSPoint) -> String? {
        let point = stack.convert(windowPoint, from: nil)
        return stack.arrangedSubviews.compactMap { $0 as? Tab }.first { $0.frame.contains(point) }?.uuid
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        registerForDraggedTypes([SessionDragCoordinator.sessionType, TerminalDragHeader.terminalType])
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 4
        stack.edgeInsets = NSEdgeInsets(top: 3, left: 5, bottom: 3, right: 5)
        scroll.drawsBackground = false
        scroll.hasHorizontalScroller = true
        scroll.scrollerStyle = .overlay
        scroll.documentView = stack
        addSubview(scroll)
        addSubview(marker)
        marker.isHidden = true
    }

    required init?(coder: NSCoder) { nil }

    func display(_ entries: [SessionListItem], selected: String?) {
        guard self.entries != entries || self.selected != selected else { return }
        let orderChanged = self.entries.map(\.uuid) != entries.map(\.uuid)
        self.entries = entries
        self.selected = selected
        let existing = stack.arrangedSubviews.compactMap { $0 as? Tab }
        let byUUID = Dictionary(uniqueKeysWithValues: existing.map { ($0.uuid, $0) })
        if orderChanged {
            existing.forEach { stack.removeArrangedSubview($0); $0.removeFromSuperview() }
        }
        for (index, entry) in entries.enumerated() {
            let button = byUUID[entry.uuid] ?? makeTab(entry.uuid)
            button.title = entry.name + entry.notificationLabel
            button.image = entry.hasNewOutput
                ? NSImage(systemSymbolName: "list.bullet", accessibilityDescription: UIStrings.text("New output"))
                : nil
            button.imagePosition = .imageTrailing
            button.tag = index
            button.alphaValue = entry.uuid == draggingUUID ? 0.35 : 1
            button.state = entry.uuid == selected ? .on : .off
            button.toolTip = ([entry.name]
                + (entry.hasNewOutput ? [UIStrings.text("New output")] : [])
                + (entry.notifications.isEmpty ? [] : [entry.notificationDetails])).joined(separator: "\n")
            if orderChanged { stack.addArrangedSubview(button) }
        }
        needsLayout = true
    }

    private func makeTab(_ uuid: String) -> Tab {
        let button = Tab(title: "", target: self, action: #selector(selectTab(_:)))
        button.uuid = uuid
        button.bar = self
        button.bezelStyle = .rounded
        button.setButtonType(.pushOnPushOff)
        button.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        button.onMiddleClick = { [weak self] in
            guard let self, middleClickCloses else { return }
            onClose?(uuid)
        }
        return button
    }

    func containsScreenPoint(_ point: NSPoint) -> Bool {
        guard !isHidden, let window, window.isVisible else { return false }
        let location = window.convertPoint(fromScreen: point)
        return bounds.insetBy(dx: -4, dy: -6).contains(convert(location, from: nil))
    }

    override func layout() {
        super.layout()
        stack.alignment = vertical ? .leading : .centerY
        scroll.frame = bounds
        let size = stack.fittingSize
        stack.setFrameSize(NSSize(width: vertical ? bounds.width : max(bounds.width, size.width),
                                  height: vertical ? max(bounds.height, size.height) : bounds.height))
        if let index = entries.firstIndex(where: { $0.uuid == selected }),
           stack.arrangedSubviews.indices.contains(index) {
            stack.scrollToVisible(stack.arrangedSubviews[index].frame)
        }
    }

    @objc private func selectTab(_ sender: NSButton) {
        guard entries.indices.contains(sender.tag) else { return }
        if entries[sender.tag].uuid == selected { sender.state = .on }
        else { onSelect?(entries[sender.tag].uuid) }
    }
}

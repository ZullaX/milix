import AppKit
import MilixCore

final class TerminalChromeView: NSView {
    private static let participatingKeyboard = NSImage(systemSymbolName: "keyboard.fill", accessibilityDescription: nil)
    private static let excludedKeyboard = NSImage(systemSymbolName: "keyboard", accessibilityDescription: nil)

    let titleField = NSTextField(labelWithString: UIStrings.text("Terminal"))
    let bellIndicator = NSImageView()
    let pendingOutputIndicator = NSImageView()
    let readOnlyIndicator = NSImageView()
    let maximizeButton = NSButton()
    let synchronizeInputButton = NSButton()
    let fixSizeButton = NSButton()
    private let viewport: TerminalViewport
    let menuButton = NSButton()
    let closeButton = NSButton()
    let searchBar = SearchBarView(frame: NSRect(x: 0, y: 0, width: 800, height: 55))
    let relaunchButton = NSButton()
    let dragHeader = TerminalDragHeader()
    private let statusField = NSTextField(labelWithString: "")
    private let statusBar = StatusBar()
    private let headerSeparator = NSBox()
    private let dim = Decoration()
    private let margin = Decoration()
    let badgeOverlay = BadgeOverlayView()
    private var marginPosition: NSLayoutConstraint?
    private var track: NSTrackingArea?
    private var dimOpacity: Double?
    weak var terminal: TerminalViewController? { didSet { dragHeader.terminal = terminal } }
    var onDrop: ((TerminalViewController, DragQuadrant) -> Bool)?
    private let dropMarker = Decoration()
    var onPointerEnter: (() -> Void)?
    var onAppearanceChange: ((NSAppearance) -> Void)?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil { onAppearanceChange?(effectiveAppearance) }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        if window != nil { onAppearanceChange?(effectiveAppearance) }
    }

    var onZoomScroll: ((Bool) -> Void)? { didSet { zoomScrollDistance = 0 } }
    private var zoomScrollDistance: CGFloat = 0

    static func routeZoomScroll(_ event: NSEvent, in window: NSWindow, at location: NSPoint) -> Bool {
        guard window.attachedSheet == nil, let content = window.contentView else { return false }
        let point = content.superview?.convert(location, from: nil) ?? location
        guard let hit = content.hitTest(point) else { return false }
        var ancestor: NSView? = hit
        while let view = ancestor {
            if let chrome = view as? TerminalChromeView, let terminal = chrome.terminal?.terminalView {
                guard hit === terminal || hit.isDescendant(of: terminal) else { return false }
                return chrome.handleZoomScroll(event)
            }
            ancestor = view.superview
        }
        return false
    }

    func handleZoomScroll(_ event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.control, .shift, .option, .command])
        guard let onZoomScroll, modifiers == .control else {
            zoomScrollDistance = 0
            return false
        }
        guard event.momentumPhase.isEmpty else { return true }
        let delta = event.scrollingDeltaY
        if event.phase.contains(.began) || event.phase.contains(.cancelled) { zoomScrollDistance = 0 }
        if event.hasPreciseScrollingDeltas {
            zoomScrollDistance += delta
            if abs(zoomScrollDistance) >= 12 {
                onZoomScroll(zoomScrollDistance > 0)
                zoomScrollDistance = 0
            }
        } else if delta != 0 {
            onZoomScroll(delta > 0)
        }
        if event.phase.contains(.ended) { zoomScrollDistance = 0 }
        return true
    }

    private final class Decoration: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }

    private final class StatusBar: NSStackView {
        override func draw(_ dirtyRect: NSRect) {
            NSColor.windowBackgroundColor.setFill()
            dirtyRect.fill()
        }
    }

    private final class TerminalViewport: NSView {
        private let terminal: NSView
        private var fixedSize: NSSize?
        var isFixed: Bool { fixedSize != nil }

        init(terminal: NSView) {
            self.terminal = terminal
            super.init(frame: terminal.frame)
            autoresizesSubviews = false
            addSubview(terminal)
        }

        required init?(coder: NSCoder) { nil }

        func toggleFixedSize() {
            if isFixed {
                fixedSize = nil
            } else if !terminal.bounds.isEmpty {
                fixedSize = terminal.frame.size
            }
            fitTerminal()
        }

        override func setFrameSize(_ newSize: NSSize) {
            super.setFrameSize(newSize)
            fitTerminal()
        }

        private func fitTerminal() {
            let available = frame.size
            guard available.width > 0, available.height > 0 else { return }
            if let fixedSize {
                let scale = min(available.width / fixedSize.width, available.height / fixedSize.height)
                let logicalSize = NSSize(width: available.width / scale, height: available.height / scale)
                setBoundsSize(logicalSize)
                terminal.setFrameOrigin(NSPoint(x: (logicalSize.width - fixedSize.width) / 2,
                                                y: (logicalSize.height - fixedSize.height) / 2))
            } else {
                setBoundsSize(available)
                terminal.setFrameOrigin(.zero)
                if terminal.frame.size != available { terminal.setFrameSize(available) }
            }
        }
    }

    init(terminalView: NSView) {
        viewport = TerminalViewport(terminal: terminalView)
        super.init(frame: NSRect(x: 0, y: 0, width: 800, height: 600))

        registerForDraggedTypes([TerminalDragHeader.terminalType])
        dropMarker.wantsLayer = true
        dropMarker.layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.24).cgColor
        dropMarker.isHidden = true

        dragHeader.toolTip = "Drag to move this terminal. Double-click to rename."
        titleField.setContentHuggingPriority(.defaultLow, for: .horizontal)
        titleField.lineBreakMode = .byTruncatingHead
        titleField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        bellIndicator.image = NSImage(systemSymbolName: "bell.fill", accessibilityDescription: "Terminal bell")
        bellIndicator.isHidden = true
        pendingOutputIndicator.image = NSImage(systemSymbolName: "text.append", accessibilityDescription: UIStrings.text("New output"))
        pendingOutputIndicator.toolTip = UIStrings.text("New output")
        pendingOutputIndicator.isHidden = true
        readOnlyIndicator.image = NSImage(systemSymbolName: "lock.fill", accessibilityDescription: UIStrings.text("Read Only"))
        readOnlyIndicator.toolTip = UIStrings.text("Read Only")
        readOnlyIndicator.isHidden = true
        menuButton.image = NSImage(systemSymbolName: "chevron.down", accessibilityDescription: "Terminal actions")
        closeButton.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: "Close terminal")
        fixSizeButton.setButtonType(.onOff)
        fixSizeButton.target = self
        fixSizeButton.action = #selector(toggleFixedGrid)
        updateFixedGridButton()
        synchronizeInputButton.setButtonType(.onOff)
        synchronizeInputButton.isHidden = true
        synchronizeInputButton.imagePosition = .imageLeft
        for button in [synchronizeInputButton, fixSizeButton, menuButton, maximizeButton, closeButton] {
            button.bezelStyle = .inline
            button.refusesFirstResponder = true
        }

        [titleField, bellIndicator, pendingOutputIndicator, readOnlyIndicator, synchronizeInputButton, fixSizeButton, menuButton, maximizeButton, closeButton].forEach { dragHeader.addArrangedSubview($0) }
        dragHeader.orientation = .horizontal
        dragHeader.distribution = .fill
        dragHeader.alignment = .centerY
        dragHeader.edgeInsets = NSEdgeInsets(top: 3, left: 8, bottom: 3, right: 6)

        headerSeparator.boxType = .separator
        relaunchButton.title = UIStrings.text("Relaunch")
        [statusField, relaunchButton].forEach { statusBar.addArrangedSubview($0) }
        statusBar.orientation = .horizontal
        statusBar.edgeInsets = NSEdgeInsets(top: 4, left: 8, bottom: 4, right: 8)
        searchBar.isHidden = true
        let top = NSStackView(views: [dragHeader, headerSeparator])
        top.orientation = .vertical
        top.alignment = .width
        top.spacing = 0

        dim.wantsLayer = true
        margin.wantsLayer = true
        margin.layer?.backgroundColor = NSColor.separatorColor.cgColor
        for child in [top, viewport, margin, badgeOverlay, dim, statusBar, searchBar] {
            child.translatesAutoresizingMaskIntoConstraints = false
            addSubview(child)
        }

        let marginLeading = margin.leadingAnchor.constraint(equalTo: viewport.leadingAnchor)
        marginPosition = marginLeading
        let separatorHeight = headerSeparator.heightAnchor.constraint(equalToConstant: 1)
        separatorHeight.priority = .defaultHigh
        NSLayoutConstraint.activate([
            top.topAnchor.constraint(equalTo: topAnchor),
            top.leadingAnchor.constraint(equalTo: leadingAnchor),
            top.trailingAnchor.constraint(equalTo: trailingAnchor),
            dragHeader.widthAnchor.constraint(equalTo: top.widthAnchor),
            viewport.topAnchor.constraint(equalTo: top.bottomAnchor),
            viewport.bottomAnchor.constraint(equalTo: bottomAnchor),
            viewport.leadingAnchor.constraint(equalTo: leadingAnchor),
            viewport.trailingAnchor.constraint(equalTo: trailingAnchor),
            separatorHeight,
            marginLeading,
            margin.topAnchor.constraint(equalTo: viewport.topAnchor),
            margin.bottomAnchor.constraint(equalTo: viewport.bottomAnchor),
            margin.widthAnchor.constraint(equalToConstant: 1),
            badgeOverlay.topAnchor.constraint(equalTo: viewport.topAnchor, constant: 8),
            badgeOverlay.bottomAnchor.constraint(equalTo: viewport.bottomAnchor, constant: -8),
            badgeOverlay.leadingAnchor.constraint(equalTo: viewport.leadingAnchor, constant: 12),
            badgeOverlay.trailingAnchor.constraint(equalTo: viewport.trailingAnchor, constant: -12),
            dim.topAnchor.constraint(equalTo: viewport.topAnchor),
            dim.bottomAnchor.constraint(equalTo: viewport.bottomAnchor),
            dim.leadingAnchor.constraint(equalTo: viewport.leadingAnchor),
            dim.trailingAnchor.constraint(equalTo: viewport.trailingAnchor),
            statusBar.bottomAnchor.constraint(equalTo: viewport.bottomAnchor),
            statusBar.leadingAnchor.constraint(equalTo: viewport.leadingAnchor),
            statusBar.trailingAnchor.constraint(equalTo: viewport.trailingAnchor),
            searchBar.topAnchor.constraint(equalTo: viewport.topAnchor),
            searchBar.leadingAnchor.constraint(equalTo: viewport.leadingAnchor),
            searchBar.trailingAnchor.constraint(equalTo: viewport.trailingAnchor)
        ])
        addSubview(dropMarker)
        setStatus(nil)
        setMargin(nil)
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { draggingUpdated(sender) }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard let source = (sender.draggingSource as? TerminalDragHeader)?.terminal,
              let terminal, source !== terminal, onDrop != nil else {
            dropMarker.isHidden = true
            return []
        }
        let quadrant = dropQuadrant(sender.draggingLocation)
        let edge: CGRectEdge
        switch quadrant {
        case .left: edge = .minXEdge
        case .right: edge = .maxXEdge
        case .top: edge = .maxYEdge
        case .bottom: edge = .minYEdge
        }
        let span = quadrant == .left || quadrant == .right ? bounds.width : bounds.height
        dropMarker.frame = bounds.divided(atDistance: span / 2, from: edge).slice
        dropMarker.isHidden = false
        return .move
    }

    override func draggingExited(_ sender: NSDraggingInfo?) { dropMarker.isHidden = true }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        dropMarker.isHidden = true
        guard let source = (sender.draggingSource as? TerminalDragHeader)?.terminal else { return false }
        guard onDrop?(source, dropQuadrant(sender.draggingLocation)) == true else { return false }
        window?.makeKeyAndOrderFront(nil)
        return true
    }

    private func dropQuadrant(_ location: NSPoint) -> DragQuadrant {
        let local = convert(location, from: nil)
        let x = local.x / max(1, bounds.width) - 0.5
        let y = local.y / max(1, bounds.height) - 0.5
        if abs(x) > abs(y) { return x < 0 ? .left : .right }
        return y < 0 ? .bottom : .top
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let track { removeTrackingArea(track) }
        let area = NSTrackingArea(rect: .zero, options: [.inVisibleRect, .mouseEnteredAndExited, .activeInKeyWindow],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        track = area
    }

    override func mouseEntered(with event: NSEvent) { onPointerEnter?() }

    var isGridFixed: Bool { viewport.isFixed }

    @objc func toggleFixedGrid() {
        layoutSubtreeIfNeeded()
        viewport.toggleFixedSize()
        updateFixedGridButton()
    }

    private func updateFixedGridButton() {
        let fixed = viewport.isFixed
        let label = UIStrings.text(fixed ? "Unlock terminal grid" : "Fix terminal grid")
        fixSizeButton.image = NSImage(systemSymbolName: fixed ? "lock.fill" : "lock.open", accessibilityDescription: label)
        fixSizeButton.toolTip = label
        fixSizeButton.setAccessibilityLabel(label)
        fixSizeButton.state = fixed ? .on : .off
    }

    func setSynchronization(visible: Bool, participating: Bool) {
        let button = synchronizeInputButton
        button.isHidden = !visible
        button.state = participating ? .on : .off
        button.image = participating ? Self.participatingKeyboard : Self.excludedKeyboard
        button.title = participating ? "✓" : "−"
        let label = UIStrings.text(participating
            ? "Disable input synchronization for this terminal"
            : "Enable input synchronization for this terminal")
        button.toolTip = label
        button.setAccessibilityLabel(label)
    }

    func setMaximized(_ maximized: Bool, canMaximize: Bool) {
        let label = UIStrings.text(maximized ? "Restore Terminal" : "Maximize Terminal")
        let symbol = maximized ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right"
        maximizeButton.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
        maximizeButton.toolTip = label
        maximizeButton.isEnabled = canMaximize
    }

    func setHeader(visible: Bool, small: Bool) {
        dragHeader.isHidden = !visible
        headerSeparator.isHidden = !visible
        titleField.font = .systemFont(ofSize: small ? NSFont.smallSystemFontSize : NSFont.systemFontSize)
    }

    func setStatus(_ text: String?) {
        statusField.stringValue = text ?? ""
        statusBar.isHidden = text == nil
    }

    func setDimOpacity(_ opacity: Double) {
        guard dimOpacity != opacity else { return }
        dimOpacity = opacity
        dim.layer?.backgroundColor = NSColor.black.withAlphaComponent(opacity).cgColor
        dim.isHidden = opacity == 0
    }

    func setMargin(_ position: CGFloat?) {
        marginPosition?.constant = position ?? 0
        margin.isHidden = position == nil
    }

    required init?(coder: NSCoder) { nil }
}

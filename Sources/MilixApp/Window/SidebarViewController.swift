import AppKit

final class SidebarViewController: NSViewController, NSTableViewDataSource, NSTableViewDelegate {
    private final class SidebarTable: NSTableView, SessionListDragSource {
        weak var owner: SidebarViewController?
        var dragTabs: SessionTabBarView? { owner?.pairedTabs }
        var onMiddleClick: ((Int) -> Void)?
        override func keyDown(with event: NSEvent) {
            if owner?.handleNavigationKey(event) == true { return }
            switch event.keyCode {
            case 36, 76: owner?.openSelectedSession()
            default: super.keyDown(with: event)
            }
        }
        override func keyUp(with event: NSEvent) {
            if owner?.handleNavigationKey(event) != true { super.keyUp(with: event) }
        }
        override func otherMouseDown(with event: NSEvent) {
            if event.buttonNumber == 2 { onMiddleClick?(row(at: convert(event.locationInWindow, from: nil))) }
            else { super.otherMouseDown(with: event) }
        }
    }

    private final class SidebarRow: NSTableRowView {
        override var interiorBackgroundStyle: NSView.BackgroundStyle { .normal }
        override var isSelected: Bool {
            didSet { needsDisplay = true }
        }

        override func draw(_ dirtyRect: NSRect) {
            super.draw(dirtyRect)
            guard isSelected else { return }
            let outline = NSBezierPath(roundedRect: bounds.insetBy(dx: 3, dy: 2), xRadius: 4, yRadius: 4)
            NSColor.systemGray.setStroke()
            outline.lineWidth = 1
            outline.stroke()
        }
    }

    private final class SessionCell: NSTableCellView {
        private let title = NSTextField(labelWithString: "")
        let preview = NSImageView()
        private let closeButton = NSButton()
        private let badge = NSTextField(labelWithString: "")
        var onClose: (() -> Void)?

        override init(frame: NSRect) {
            super.init(frame: frame)
            title.lineBreakMode = .byTruncatingTail
            textField = title
            preview.imageScaling = .scaleProportionallyUpOrDown
            let thumbnail = NSView()
            thumbnail.addSubview(preview)
            thumbnail.addSubview(badge)
            thumbnail.addSubview(closeButton)
            badge.identifier = NSUserInterfaceItemIdentifier("session-notification-count")
            badge.font = .monospacedDigitSystemFont(ofSize: 11, weight: .semibold)
            badge.textColor = .labelColor
            badge.wantsLayer = true
            badge.layer?.backgroundColor = NSColor.windowBackgroundColor.withAlphaComponent(0.9).cgColor
            badge.layer?.cornerRadius = 4
            badge.setAccessibilityLabel(UIStrings.text("Notifications"))
            badge.translatesAutoresizingMaskIntoConstraints = false
            preview.translatesAutoresizingMaskIntoConstraints = false
            closeButton.translatesAutoresizingMaskIntoConstraints = false
            closeButton.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: UIStrings.text("Close Session"))
            closeButton.toolTip = UIStrings.text("Close Session")
            closeButton.bezelStyle = .inline
            closeButton.refusesFirstResponder = true
            closeButton.target = self
            closeButton.action = #selector(closeSession)
            let stack = NSStackView(views: [thumbnail, title])
            stack.orientation = .vertical
            stack.alignment = .leading
            stack.spacing = 4
            stack.translatesAutoresizingMaskIntoConstraints = false
            addSubview(stack)
            NSLayoutConstraint.activate([
                stack.topAnchor.constraint(equalTo: topAnchor, constant: 5),
                stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -5),
                stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
                stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
                thumbnail.heightAnchor.constraint(equalToConstant: 80),
                thumbnail.widthAnchor.constraint(equalTo: stack.widthAnchor),
                preview.topAnchor.constraint(equalTo: thumbnail.topAnchor),
                preview.bottomAnchor.constraint(equalTo: thumbnail.bottomAnchor),
                preview.leadingAnchor.constraint(equalTo: thumbnail.leadingAnchor),
                preview.trailingAnchor.constraint(equalTo: thumbnail.trailingAnchor),
                badge.topAnchor.constraint(equalTo: thumbnail.topAnchor, constant: 3),
                badge.leadingAnchor.constraint(equalTo: thumbnail.leadingAnchor, constant: 3),
                closeButton.topAnchor.constraint(equalTo: thumbnail.topAnchor, constant: 3),
                closeButton.trailingAnchor.constraint(equalTo: thumbnail.trailingAnchor, constant: -3),
                title.widthAnchor.constraint(equalTo: stack.widthAnchor)
            ])
        }

        required init?(coder: NSCoder) { nil }

        @objc private func closeSession() { onClose?() }

        func display(_ item: SessionListItem, image: NSImage?) {
            title.stringValue = item.name
            badge.isHidden = item.notifications.isEmpty
            badge.stringValue = " \(item.notifications.count) "
            badge.toolTip = item.notificationDetails
            preview.image = image
        }
    }

    var thumbnailForSession: ((String) -> NSImage?)?

    private let table = SidebarTable()
    private var items: [SessionListItem] = []
    var middleClickCloses = false
    weak var pairedTabs: SessionTabBarView?
    var onDismiss: (() -> Void)?
    var onDetach: ((String, NSPoint) -> Void)?
    var onSessionDrop: ((String, SessionTabBarView, String?) -> Bool)?
    var onTerminalDrop: ((TerminalViewController, String) -> Bool)?
    var onSelect: ((String) -> Void)?
    var onClose: ((String) -> Void)?
    var onReorder: ((Int, Int) -> Void)?

    override func loadView() {
        table.owner = self
        table.registerForDraggedTypes([SessionDragCoordinator.sessionType, TerminalDragHeader.terminalType])
        table.setDraggingSourceOperationMask(.move, forLocal: true)
        table.headerView = nil
        table.addTableColumn(NSTableColumn(identifier: NSUserInterfaceItemIdentifier("session")))
        table.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        table.rowHeight = 110
        table.style = .plain
        table.selectionHighlightStyle = .none
        table.focusRingType = .none
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.action = #selector(openClickedSession)
        table.onMiddleClick = { [weak self] row in
            guard let self, middleClickCloses, items.indices.contains(row) else { return }
            onClose?(items[row].uuid)
        }
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        scroll.documentView = table
        view = scroll
    }

    func display(_ items: [SessionListItem], selected: String?) {
        _ = view
        if self.items != items {
            self.items = items
            table.reloadData()
        }
        if let index = items.firstIndex(where: { $0.uuid == selected }), index != table.selectedRow {
            table.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false)
            table.scrollRowToVisible(index)
        }
    }

    func handleNavigationKey(_ event: NSEvent) -> Bool {
        guard table.window?.firstResponder === table else { return false }
        let modifiers = event.modifierFlags.intersection([.control, .command, .option, .shift])
        if event.keyCode == 53 {
            if event.type == .keyUp { onDismiss?() }
            return true
        }
        if modifiers.isEmpty, let digits = event.characters?.utf8, digits.count == 1,
           let digit = digits.first, (48...57).contains(digit) {
            let index = (Int(digit - 48) + 9) % 10
            // Selection happens on release so repeats do not reach the newly focused terminal.
            if event.type == .keyUp, items.indices.contains(index) { onSelect?(items[index].uuid) }
            return true
        }
        guard event.type == .keyDown, modifiers == .control,
              event.keyCode == 116 || event.keyCode == 121 else { return false }
        let index = table.selectedRow
        let destination = index + (event.keyCode == 116 ? -1 : 1)
        if items.indices.contains(index), items.indices.contains(destination), let onReorder {
            onReorder(index, destination)
            table.selectRowIndexes(IndexSet(integer: destination), byExtendingSelection: false)
            table.scrollRowToVisible(destination)
        }
        return true
    }

    func numberOfRows(in tableView: NSTableView) -> Int { items.count }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        SidebarRow()
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard items.indices.contains(row) else { return nil }
        let item = items[row]
        let identifier = NSUserInterfaceItemIdentifier("session-preview")
        let cell = tableView.makeView(withIdentifier: identifier, owner: self) as? SessionCell ?? SessionCell()
        cell.identifier = identifier
        cell.display(item, image: thumbnailForSession?(item.uuid))
        cell.onClose = { [weak self] in self?.onClose?(item.uuid) }
        return cell
    }

    func updateThumbnail(for id: String) {
        guard let row = items.firstIndex(where: { $0.uuid == id }),
              let cell = table.view(atColumn: 0, row: row, makeIfNecessary: false) as? SessionCell else { return }
        cell.preview.image = thumbnailForSession?(id)
    }

    func tableView(_ tableView: NSTableView, pasteboardWriterForRow row: Int) -> NSPasteboardWriting? {
        guard items.indices.contains(row) else { return nil }
        let board = NSPasteboardItem()
        board.setString(items[row].uuid, forType: SessionDragCoordinator.sessionType)
        return board
    }

    func tableView(_ tableView: NSTableView, draggingSession session: NSDraggingSession, endedAt screenPoint: NSPoint,
                   operation: NSDragOperation) {
        guard operation.isEmpty, !(NSApp.currentEvent?.type == .keyDown && NSApp.currentEvent?.keyCode == 53),
              let uuid = session.draggingPasteboard.string(forType: SessionDragCoordinator.sessionType) else { return }
        onDetach?(uuid, screenPoint)
    }

    func tableView(_ tableView: NSTableView, validateDrop info: NSDraggingInfo, proposedRow row: Int,
                   proposedDropOperation operation: NSTableView.DropOperation) -> NSDragOperation {
        if info.draggingSource is TerminalDragHeader, items.indices.contains(row) {
            tableView.setDropRow(row, dropOperation: .on)
            return .move
        }
        if info.draggingSource is SessionListDragSource {
            tableView.setDropRow(max(0, min(row, items.count)), dropOperation: .above)
            return .move
        }
        return []
    }

    func tableView(_ tableView: NSTableView, acceptDrop info: NSDraggingInfo, row: Int,
                   dropOperation: NSTableView.DropOperation) -> Bool {
        let target = items.indices.contains(row) ? items[row].uuid : nil
        if let source = info.draggingSource as? SessionListDragSource, let tabs = source.dragTabs,
           let uuid = info.draggingPasteboard.string(forType: SessionDragCoordinator.sessionType) {
            return onSessionDrop?(uuid, tabs, target) ?? false
        }
        if let source = info.draggingSource as? TerminalDragHeader, let terminal = source.terminal, let target {
            return onTerminalDrop?(terminal, target) ?? false
        }
        return false
    }

    func focus() { table.window?.makeFirstResponder(table) }

    @objc private func openClickedSession() {
        guard items.indices.contains(table.clickedRow) else { return }
        onSelect?(items[table.clickedRow].uuid)
    }

    fileprivate func openSelectedSession() {
        guard items.indices.contains(table.selectedRow) else { return }
        onSelect?(items[table.selectedRow].uuid)
    }
}

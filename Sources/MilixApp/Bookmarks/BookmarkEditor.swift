import AppKit
import MilixCore

enum BookmarkEditor {
    static func manage(in window: NSWindow, store: BookmarkManager = BookmarkManager()) {
        guard window.attachedSheet == nil else { return }
        do {
            let root = try store.load()
            let entries = BookmarkChooser.entries(root)
            let picker = popup(entries.map(\.label))
            let alert = NSAlert()
            alert.messageText = UIStrings.text("Manage Bookmarks")
            if !entries.isEmpty { alert.accessoryView = picker }
            alert.addButton(withTitle: UIStrings.text("Add…"))
            if !entries.isEmpty {
                alert.addButton(withTitle: UIStrings.text("Edit…"))
                alert.addButton(withTitle: UIStrings.text("Delete…"))
            }
            alert.addButton(withTitle: UIStrings.text("Done"))
            alert.beginSheetModal(for: window) { response in
                DispatchQueue.main.async {
                    if response == .alertFirstButtonReturn { add(in: window, store: store) }
                    else if entries.indices.contains(picker.indexOfSelectedItem) {
                        let entry = entries[picker.indexOfSelectedItem]
                        if response == .alertSecondButtonReturn { edit(entry.bookmark, in: window) { try store.replace(at: entry.path, with: $0) } }
                        if response == .alertThirdButtonReturn { confirmDeletion(entry, in: window, store: store) }
                    }
                }
            }
        } catch { NSAlert(error: error).beginSheetModal(for: window) }
    }

    static func add(in window: NSWindow, store: BookmarkManager = BookmarkManager(), directory: String? = nil) {
        guard window.attachedSheet == nil else { return }
        do {
            let folders = BookmarkChooser.entries(try store.load()).filter { $0.bookmark.type == .folder }
            let kinds = Bookmark.Kind.allCases
            let kind = popup(kinds.map { $0.rawValue.capitalized })
            kind.selectItem(at: directory == nil ? 3 : 1)
            let parent = popup(["Bookmarks"] + folders.map(\.label))
            let alert = NSAlert()
            alert.messageText = UIStrings.text("Add Bookmark")
            alert.accessoryView = grid([("Type", kind), ("Folder", parent)])
            alert.addButton(withTitle: UIStrings.text("Continue"))
            alert.addButton(withTitle: UIStrings.text("Cancel"))
            alert.beginSheetModal(for: window) { response in
                guard response == .alertFirstButtonReturn, kinds.indices.contains(kind.indexOfSelectedItem) else { return }
                let type = kinds[kind.indexOfSelectedItem]
                let index = parent.indexOfSelectedItem - 1
                let path = folders.indices.contains(index) ? folders[index].path : []
                let item = Bookmark(type: type, name: "", list: type == .folder ? [] : nil,
                                    path: type == .path ? directory : nil, protocolType: type == .remote ? .ssh : nil)
                DispatchQueue.main.async { edit(item, in: window) { try store.add($0, in: path) } }
            }
        } catch { NSAlert(error: error).beginSheetModal(for: window) }
    }

    private static func edit(_ item: Bookmark, in window: NSWindow, save: @escaping (Bookmark) throws -> Void) {
        let name = NSTextField(string: item.name)
        let path = NSTextField(string: item.path ?? "")
        let host = NSTextField(string: item.host ?? "")
        let user = NSTextField(string: item.user ?? "")
        let parameters = NSTextField(string: item.params ?? "")
        let port = NSTextField(string: item.port.map(String.init) ?? "")
        let command = NSTextField(string: item.command ?? "")
        let protocols = Bookmark.RemoteProtocol.allCases
        let transport = popup(protocols.map(\.rawValue))
        transport.selectItem(at: protocols.firstIndex(of: item.protocolType ?? .ssh) ?? 0)
        let rows: [(String, NSView)]
        switch item.type {
        case .folder: rows = [("Name", name)]
        case .path: rows = [("Name", name), ("Directory", path)]
        case .command: rows = [("Name", name), ("Command", command)]
        case .remote: rows = [("Name", name), ("Protocol", transport), ("Host", host), ("User", user),
                              ("Port", port), ("Parameters", parameters), ("Remote command", command)]
        }
        let alert = NSAlert()
        alert.messageText = item.name.isEmpty ? UIStrings.text("Add Bookmark") : UIStrings.text("Edit Bookmark")
        alert.accessoryView = grid(rows)
        alert.addButton(withTitle: UIStrings.text("Save"))
        alert.addButton(withTitle: UIStrings.text("Cancel"))
        alert.beginSheetModal(for: window) { response in
            guard response == .alertFirstButtonReturn else { return }
            var value = item
            value.name = name.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if value.type == .path { value.path = path.stringValue }
            if value.type == .remote {
                value.host = host.stringValue
                value.user = user.stringValue
                value.params = parameters.stringValue
                value.protocolType = protocols[transport.indexOfSelectedItem]
                value.port = Int(port.stringValue)
            }
            if value.type == .remote || value.type == .command { value.command = command.stringValue }
            if value.name.isEmpty || (value.type != .folder && value.terminalCommand == nil) ||
                (!port.stringValue.isEmpty && !(1...65535).contains(value.port ?? 0)) {
                DispatchQueue.main.async {
                    let warning = NSAlert()
                    warning.messageText = UIStrings.text("Bookmark is incomplete")
                    warning.informativeText = UIStrings.text("Enter a name, the required target and a valid port if applicable.")
                    warning.beginSheetModal(for: window) { _ in
                        DispatchQueue.main.async { edit(value, in: window, save: save) }
                    }
                }
                return
            }
            do { try save(value) }
            catch { DispatchQueue.main.async { NSAlert(error: error).beginSheetModal(for: window) } }
        }
    }

    private static func confirmDeletion(_ entry: BookmarkChooser.Entry, in window: NSWindow, store: BookmarkManager) {
        let alert = NSAlert()
        alert.messageText = UIStrings.text("Delete Bookmark?")
        alert.informativeText = entry.label
        alert.addButton(withTitle: UIStrings.text("Cancel"))
        alert.addButton(withTitle: UIStrings.text("Delete"))
        alert.beginSheetModal(for: window) { response in
            guard response == .alertSecondButtonReturn else { return }
            do { try store.remove(at: entry.path) }
            catch { DispatchQueue.main.async { NSAlert(error: error).beginSheetModal(for: window) } }
        }
    }

    private static func popup(_ values: [String]) -> NSPopUpButton {
        let picker = NSPopUpButton(frame: .zero)
        picker.addItems(withTitles: values)
        return picker
    }

    private static func grid(_ fields: [(String, NSView)]) -> NSGridView {
        let view = NSGridView(views: fields.map { [NSTextField(labelWithString: $0.0), $0.1] })
        for (_, field) in fields { field.widthAnchor.constraint(greaterThanOrEqualToConstant: 240).isActive = true }
        view.frame.size = view.fittingSize
        return view
    }
}

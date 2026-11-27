import AppKit
import MilixCore

enum BookmarkChooser {
    struct Entry {
        let path: [Int]
        let label: String
        let bookmark: Bookmark
    }

    static func entries(_ root: Bookmark, path: [Int] = [], parent: [String] = []) -> [Entry] {
        (root.list ?? []).enumerated().flatMap { index, item in
            let location = path + [index]
            let names = parent + [item.name]
            return [Entry(path: location, label: names.joined(separator: " › "), bookmark: item)]
                + entries(item, path: location, parent: names)
        }
    }

    static func present(in window: NSWindow, store: BookmarkManager = BookmarkManager(), insert: @escaping (String) -> Void) {
        guard window.attachedSheet == nil else { return }
        do {
            let entries = entries(try store.load())
            let commands = entries.filter { $0.bookmark.terminalCommand != nil }
            let picker = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 350, height: 28))
            picker.addItems(withTitles: commands.map(\.label))
            let alert = NSAlert()
            alert.messageText = UIStrings.text("Bookmarks")
            if commands.isEmpty { alert.informativeText = UIStrings.text("Add a command, directory, or remote connection.") }
            else { alert.accessoryView = picker; alert.addButton(withTitle: UIStrings.text("Insert")) }
            alert.addButton(withTitle: UIStrings.text("Manage…"))
            alert.addButton(withTitle: UIStrings.text("Cancel"))
            alert.beginSheetModal(for: window) { response in
                let managed = commands.isEmpty ? response == .alertFirstButtonReturn : response == .alertSecondButtonReturn
                if managed {
                    DispatchQueue.main.async { BookmarkEditor.manage(in: window, store: store) }
                } else if response == .alertFirstButtonReturn, commands.indices.contains(picker.indexOfSelectedItem),
                          let command = commands[picker.indexOfSelectedItem].bookmark.terminalCommand {
                    insert(command)
                }
            }
        } catch { NSAlert(error: error).beginSheetModal(for: window) }
    }
}

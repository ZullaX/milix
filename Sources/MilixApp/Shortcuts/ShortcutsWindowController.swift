import AppKit
import MilixCore

enum ShortcutsWindowController {
    static func show(in window: NSWindow?) {
        guard let window, window.attachedSheet == nil else { return }
        let bindings = KeybindingsStore().allBindings().filter { GTKAccelerator($0.value) != nil }.sorted { $0.key < $1.key }
        let list = NSTextView(frame: NSRect(x: 0, y: 0, width: 430, height: 330))
        list.isEditable = false
        list.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        list.string = bindings.map { id, shortcut in
            id + "\t" + shortcut.replacingOccurrences(of: "<Primary>", with: "⌘")
                .replacingOccurrences(of: "<Super>", with: "⌘")
                .replacingOccurrences(of: "<Ctrl>", with: "⌃")
                .replacingOccurrences(of: "<Alt>", with: "⌥")
                .replacingOccurrences(of: "<Shift>", with: "⇧")
        }.joined(separator: "\n")
        let scroll = NSScrollView(frame: list.frame)
        scroll.documentView = list
        scroll.hasVerticalScroller = true
        let alert = NSAlert()
        alert.messageText = UIStrings.text("Keyboard Shortcuts")
        alert.accessoryView = scroll
        alert.beginSheetModal(for: window)
    }
}

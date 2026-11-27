import AppKit
import MilixCore

enum AdvancedPasteViewController {
    static func present(text: String, settings: AppSettings, in window: NSWindow, paste: @escaping (String) -> Void) {
        guard window.attachedSheet == nil else { return }
        let editor = NSTextView(frame: NSRect(x: 0, y: 0, width: 490, height: 190))
        editor.isRichText = false
        editor.isAutomaticQuoteSubstitutionEnabled = false
        editor.isAutomaticDashSubstitutionEnabled = false
        editor.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        editor.string = text
        editor.isVerticallyResizable = true
        editor.autoresizingMask = [.width]
        let scroll = NSScrollView(frame: editor.frame)
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        scroll.documentView = editor
        let normal = toggle(UIStrings.text("Normalize CRLF and CR to LF"), settings.advancedPasteReplaceCrlf)
        let tabs = toggle(UIStrings.text("Expand tabs to spaces"), settings.advancedPasteReplaceTabs)
        let first = toggle(UIStrings.text("Strip first character on each line"), settings.pasteStripFirstChar)
        let trailing = toggle(UIStrings.text("Strip trailing whitespace"), settings.pasteStripTrailingWhitespace)
        let tabWidth = NSTextField(string: String(settings.advancedPasteSpaceCount))
        tabWidth.widthAnchor.constraint(equalToConstant: 55).isActive = true
        tabWidth.setAccessibilityLabel(UIStrings.text("Spaces per tab"))
        let tabRow = NSStackView(views: [tabs, tabWidth])
        tabRow.orientation = .horizontal
        let content = NSStackView(views: [scroll, tabRow, normal, first, trailing])
        content.orientation = .vertical
        content.alignment = .leading
        scroll.widthAnchor.constraint(equalToConstant: 490).isActive = true
        scroll.heightAnchor.constraint(equalToConstant: 190).isActive = true
        content.frame.size = content.fittingSize
        let alert = NSAlert()
        alert.messageText = UIStrings.text("Advanced Paste")
        alert.informativeText = UIStrings.text("Review the text before sending it to the terminal.")
        alert.accessoryView = content
        alert.addButton(withTitle: UIStrings.text("Cancel"))
        alert.addButton(withTitle: UIStrings.text("Paste"))
        alert.beginSheetModal(for: window) { response in
            guard response == .alertSecondButtonReturn else { return }
            let width = min(32, max(1, tabWidth.integerValue))
            let transformer = AdvancedPasteTransformer(normalizeLineEndings: normal.state == .on,
                                                       tabWidth: tabs.state == .on ? width : nil,
                                                       stripFirstCharacter: first.state == .on,
                                                       stripTrailingWhitespace: trailing.state == .on)
            settings.advancedPasteReplaceTabs = tabs.state == .on
            settings.advancedPasteReplaceCrlf = normal.state == .on
            settings.advancedPasteSpaceCount = width
            paste(transformer.transform(editor.string))
        }
    }

    private static func toggle(_ title: String, _ enabled: Bool) -> NSButton {
        let button = NSButton(checkboxWithTitle: title, target: nil, action: nil)
        button.state = enabled ? .on : .off
        return button
    }
}

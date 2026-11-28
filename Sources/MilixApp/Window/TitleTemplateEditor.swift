import AppKit
import SwiftUI

enum TitleTemplateScope {
    case terminal, session, window

    var groups: [(String, [(String, String)])] {
        let terminal = ("Terminal", [
            ("Title", "title"), ("Icon title", "iconTitle"), ("ID", "id"),
            ("Directory", "directory"), ("Hostname", "hostname"), ("Username", "username"),
            ("Columns", "columns"), ("Rows", "rows"), ("Process", "process"),
            ("Read Only", "status.readonly"), ("Monitor Silence", "status.silence"),
            ("Synchronize Input", "status.input-sync"),
        ])
        let session = ("Session", [
            ("Terminal count", "terminalCount"), ("Terminal number", "terminalNumber"),
            ("Active terminal title", "activeTerminalTitle"),
        ])
        let window = ("Window", [
            ("Application name", "appName"), ("Session name", "sessionName"),
            ("Session number", "sessionNumber"), ("Session count", "sessionCount"),
        ])
        switch self {
        case .terminal: return [terminal]
        case .session: return [terminal, session]
        case .window: return [terminal, session, window]
        }
    }
}

final class TitleTokenButton: NSButton {
    private weak var field: NSTextField?
    var onInsertWithoutEditor: ((String) -> Void)?
    let tokenMenu = NSMenu()

    init(field: NSTextField, scope: TitleTemplateScope) {
        self.field = field
        super.init(frame: .zero)
        title = UIStrings.text("Variables") + " ▾"
        bezelStyle = .rounded
        refusesFirstResponder = true
        target = self
        action = #selector(showTokenMenu)
        for (group, tokens) in scope.groups {
            let item = tokenMenu.addItem(withTitle: UIStrings.text(group), action: nil, keyEquivalent: "")
            let submenu = NSMenu()
            item.submenu = submenu
            for (label, key) in tokens {
                let variable = submenu.addItem(withTitle: UIStrings.text(label), action: #selector(insertToken(_:)), keyEquivalent: "")
                variable.representedObject = "${" + key + "}"
                variable.target = self
            }
        }
        tokenMenu.addItem(.separator())
        tokenMenu.addItem(withTitle: UIStrings.text("Help"), action: #selector(openHelp), keyEquivalent: "").target = self
    }

    required init?(coder: NSCoder) { nil }

    @objc private func showTokenMenu() {
        tokenMenu.popUp(positioning: nil, at: NSPoint(x: 0, y: bounds.minY), in: self)
    }

    @objc private func insertToken(_ item: NSMenuItem) {
        guard let field, let token = item.representedObject as? String else { return }
        if let editor = field.currentEditor() {
            editor.insertText(token)
        } else {
            field.stringValue += token
            onInsertWithoutEditor?(field.stringValue)
        }
    }

    @objc private func openHelp() {
        if let url = URL(string: "https://gnunn1.github.io/tilix-web/manual/title/") {
            NSWorkspace.shared.open(url)
        }
    }
}

struct TitleTemplateField: NSViewRepresentable {
    let label: String
    @Binding var text: String
    let scope: TitleTemplateScope

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var text: Binding<String>
        weak var field: NSTextField?

        init(text: Binding<String>) { self.text = text }

        func controlTextDidChange(_ notification: Notification) {
            if let field { text.wrappedValue = field.stringValue }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    func makeNSView(context: Context) -> NSStackView {
        let field = NSTextField(string: text)
        field.placeholderString = UIStrings.text(label)
        field.setAccessibilityLabel(UIStrings.text(label))
        field.delegate = context.coordinator
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        context.coordinator.field = field
        let button = TitleTokenButton(field: field, scope: scope)
        button.onInsertWithoutEditor = { [weak coordinator = context.coordinator] in coordinator?.text.wrappedValue = $0 }
        let caption = NSTextField(labelWithString: UIStrings.text(label))
        let stack = NSStackView(views: [caption, field, button])
        stack.orientation = .horizontal
        stack.alignment = .centerY
        return stack
    }

    func updateNSView(_ view: NSStackView, context: Context) {
        context.coordinator.text = $text
        if let field = context.coordinator.field, field.currentEditor() == nil, field.stringValue != text {
            field.stringValue = text
        }
    }
}

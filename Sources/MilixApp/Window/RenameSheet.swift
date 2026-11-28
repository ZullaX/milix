import AppKit

final class RenameSheet: NSWindowController {
    private let input = NSTextField(frame: NSRect(x: 20, y: 58, width: 320, height: 24))
    private var accepted: String?

    private init(title: String, initial: String, scope: TitleTemplateScope) {
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 470, height: 105),
                            styleMask: [.titled], backing: .buffered, defer: false)
        super.init(window: panel)
        panel.title = title
        panel.isReleasedWhenClosed = false

        input.stringValue = initial
        input.setAccessibilityLabel(UIStrings.text("Name"))
        input.target = self
        input.action = #selector(confirm)
        panel.contentView?.addSubview(input)
        let variables = TitleTokenButton(field: input, scope: scope)
        variables.frame = NSRect(x: 344, y: 55, width: 106, height: 29)
        panel.contentView?.addSubview(variables)

        let cancel = NSButton(title: UIStrings.text("Cancel"), target: self, action: #selector(dismiss))
        cancel.bezelStyle = .rounded
        cancel.keyEquivalent = "\u{1B}"
        panel.contentView?.addSubview(cancel)

        let rename = NSButton(title: UIStrings.text("Rename"), target: self, action: #selector(confirm))
        rename.bezelStyle = .rounded
        rename.keyEquivalent = "\r"
        let renameWidth = max(94, rename.fittingSize.width)
        let cancelWidth = max(90, cancel.fittingSize.width)
        rename.frame = NSRect(x: 450 - renameWidth, y: 17, width: renameWidth, height: 29)
        cancel.frame = NSRect(x: rename.frame.minX - 5 - cancelWidth, y: 17, width: cancelWidth, height: 29)
        panel.contentView?.addSubview(rename)

        panel.defaultButtonCell = rename.cell as? NSButtonCell
        panel.initialFirstResponder = input
    }

    required init?(coder: NSCoder) { nil }

    static func show(title: String, initial: String, scope: TitleTemplateScope, in parent: NSWindow, apply: @escaping (String) -> Void) {
        guard parent.attachedSheet == nil else { return }
        let controller = RenameSheet(title: title, initial: initial, scope: scope)
        guard let panel = controller.window else { return }
        parent.beginSheet(panel) { response in
            guard response == .OK, let name = controller.accepted else { return }
            // Let AppKit finish reverting the modal key and responder state before rebuilding the terminal or tab views.
            DispatchQueue.main.async { apply(name) }
        }
        panel.makeFirstResponder(controller.input)
        controller.input.selectText(nil)
    }

    @objc private func confirm() {
        guard accepted == nil, let panel = window, let parent = panel.sheetParent else { return }
        accepted = input.currentEditor()?.string ?? input.stringValue
        parent.endSheet(panel, returnCode: .OK)
    }

    @objc private func dismiss() {
        guard let panel = window else { return }
        panel.sheetParent?.endSheet(panel, returnCode: .cancel)
    }
}

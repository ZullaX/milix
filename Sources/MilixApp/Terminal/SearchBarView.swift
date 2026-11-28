import AppKit
import MilixCore
import struct SwiftTerm.SearchOptions

final class SearchBarView: NSView, NSSearchFieldDelegate {
    private let field = NSSearchField()
    private let matchCase = NSButton(checkboxWithTitle: UIStrings.text("Case"), target: nil, action: nil)
    private let wholeWord = NSButton(checkboxWithTitle: UIStrings.text("Word"), target: nil, action: nil)
    private let regex = NSButton(checkboxWithTitle: UIStrings.text("Regex"), target: nil, action: nil)
    private let wrap = NSButton(checkboxWithTitle: UIStrings.text("Wrap"), target: nil, action: nil)
    private let status = NSTextField(labelWithString: "")
    private var hasLoadedDefaults = false
    var onSearch: ((TerminalSearchQuery) -> Bool)?
    var onDismiss: (() -> Void)?
    var onCriteriaChange: (() -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        field.placeholderString = UIStrings.text("Find in terminal")
        field.delegate = self
        field.target = self
        field.action = #selector(previous)
        field.sendsSearchStringImmediately = false
        field.sendsWholeSearchString = true
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let previous = makeButton("chevron.up", label: UIStrings.text("Previous match"), action: #selector(previous))
        let next = makeButton("chevron.down", label: UIStrings.text("Next match"), action: #selector(next))
        let close = makeButton("xmark", label: UIStrings.text("Close find bar"), action: #selector(dismiss))
        let entry = NSStackView(views: [field, previous, next, close])
        entry.orientation = .horizontal
        let options = NSStackView(views: [matchCase, wholeWord, regex, wrap, status])
        options.orientation = .horizontal
        for button in [matchCase, wholeWord, regex] {
            button.target = self
            button.action = #selector(criteriaChanged)
        }
        status.textColor = .secondaryLabelColor
        status.lineBreakMode = .byTruncatingTail
        status.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let rows = NSStackView(views: [entry, options])
        rows.orientation = .vertical
        rows.alignment = .width
        rows.spacing = 4
        rows.translatesAutoresizingMaskIntoConstraints = false
        addSubview(rows)
        NSLayoutConstraint.activate([
            rows.topAnchor.constraint(equalTo: topAnchor, constant: 5),
            rows.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            rows.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            rows.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -5)
        ])
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.windowBackgroundColor.setFill()
        dirtyRect.fill()
    }

    var ownsFieldEditor: Bool { field.currentEditor() != nil && window?.firstResponder === field.currentEditor() }

    func show(settings: AppSettings) {
        let forceRegex = settings.alwaysUseRegexInSearch
        if !hasLoadedDefaults {
            hasLoadedDefaults = true
            matchCase.state = settings.searchDefaultMatchCase ? .on : .off
            wholeWord.state = settings.searchDefaultMatchEntireWord ? .on : .off
            regex.state = forceRegex || settings.searchDefaultMatchAsRegex ? .on : .off
            regex.isEnabled = !forceRegex
            wrap.state = settings.searchDefaultWrapAround ? .on : .off
        } else if regex.isEnabled == forceRegex {
            regex.isEnabled = !forceRegex
            let state: NSControl.StateValue = forceRegex ? .on : .off
            if regex.state != state {
                regex.state = state
                criteriaChanged()
            }
        }
        isHidden = false
        window?.makeFirstResponder(field)
        field.selectText(nil)
    }

    func perform(_ direction: SearchDirection) {
        let term = field.stringValue
        guard !term.isEmpty else { status.stringValue = ""; return }
        var mode: SearchMatchMode = []
        if matchCase.state == .on { mode.insert(.caseSensitive) }
        if wholeWord.state == .on { mode.insert(.wholeWord) }
        guard validateExpression(term) else { return }
        if regex.state == .on { mode.insert(.regularExpression) }
        let query = TerminalSearchQuery(text: term, matchMode: mode, direction: direction, wrapAround: wrap.state == .on)
        status.stringValue = onSearch?(query) == true ? "" : UIStrings.text("No further match")
    }

    func controlTextDidChange(_ notification: Notification) { criteriaChanged() }

    @objc private func criteriaChanged() {
        onCriteriaChange?()
        _ = validateExpression(field.stringValue)
    }

    private func validateExpression(_ term: String) -> Bool {
        if regex.state == .on, !term.isEmpty, !SearchOptions.isValidRegex(term, wholeWord: wholeWord.state == .on) {
            status.stringValue = UIStrings.text("Invalid expression")
            return false
        }
        status.stringValue = ""
        return true
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.cancelOperation(_:)) { dismiss(); return true }
        if commandSelector == #selector(NSResponder.insertNewline(_:)) {
            perform(NSApp.currentEvent?.modifierFlags.contains(.shift) == true ? .forward : .backward)
            return true
        }
        return false
    }

    private func makeButton(_ symbol: String, label: String, action: Selector) -> NSButton {
        let button = NSButton(image: NSImage(systemSymbolName: symbol, accessibilityDescription: label) ?? NSImage(),
                              target: self, action: action)
        button.bezelStyle = .inline
        button.toolTip = label
        return button
    }

    @objc private func next() { perform(.forward) }
    @objc private func previous() { perform(.backward) }
    @objc func dismiss() { isHidden = true; onDismiss?() }
}

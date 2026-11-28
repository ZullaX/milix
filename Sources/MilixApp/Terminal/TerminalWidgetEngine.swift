import AppKit
import MilixCore

enum SyncInputEvent {
    case raw(Data)
    case key(NSEvent)
    case paste(String)
    case committedText(String, key: NSEvent?)
    case reset(clear: Bool)
    case terminalNumber

    var requiresWritableTerminal: Bool {
        if case .reset = self { return false }
        return true
    }
}

struct TerminalOutputPosition: Equatable {
    let row: Int
    let column: Int
    let line: String?
}

protocol TerminalWidgetEngine: TerminalEngineProtocol {
    var foregroundProcess: (foreground: Int32, shell: Int32)? { get }
    var iconTitle: String? { get }
    var localWorkingDirectory: String? { get }
    var directoryHost: String? { get }
    var directoryUser: String? { get }
    var onOutput: (() -> Void)? { get set }
    var onRenderedOutput: (() -> Void)? { get set }
    var onPendingOutputChange: ((Bool) -> Void)? { get set }
    var onApplicationNotification: ((String, String) -> Void)? { get set }
    var onShellSignal: ((ShellSignalParser.Signal) -> Void)? { get set }
    var onRawInput: ((Data) -> Void)? { get set }
    var onKeyInput: ((NSEvent) -> Void)? { get set }
    var onCommittedText: ((String, NSEvent?) -> Void)? { get set }
    func replayCommittedText(_ text: String, key: NSEvent?)
    func replayKeyInput(_ event: NSEvent)
    var onResize: (() -> Void)? { get set }
    var onPrimaryPasteRequest: (() -> Void)? { get set }
    func getSelectedHTML() -> String?
    var onPasteRequest: (() -> Void)? { get set }
    func setTextBlinkMode(_ mode: TextBlinkMode)
    func setAllowsBoldText(_ allowed: Bool)
    func setWordCharacterExceptions(_ exceptions: String)
    func setAmbiguousWidth(_ width: CjkWidth)
    func setEncoding(_ name: String)
    func feedWireBytes(_ data: Data)
    func setEraseBindings(backspace: EraseBinding, delete: EraseBinding)
    func setReadOnly(_ readOnly: Bool)
    func setOverlayScrollbar(_ enabled: Bool)
    func setCellWidthScale(_ scale: Double)
    var cellWidth: CGFloat? { get }
    func setCellHeightScale(_ scale: Double)
    func setBackgroundOpacity(_ opacity: Double)
    func setRewrapOnResize(_ enabled: Bool)
    func viewSize(columns: Int, rows: Int) -> NSSize?
    func configureDisplay(showScrollbar: Bool, boldIsBright: Bool, scrollOnInput: Bool, scrollOnOutput: Bool)
    var onCustomLink: ((HyperlinkMatcher.Match) -> Void)? { get set }
    func configureHyperlinks(_ entries: [String])
    func scrollbackData() -> Data
    func takeTriggerText(maximumLines: Int?) -> (text: String, previousEnd: Int)?
    func recentOutputPosition() -> TerminalOutputPosition?
    func resetTriggerCursor()
    func navigatePrompt(forward: Bool) -> Bool
    func pasteText(_ text: String)
    func clearSearch()
    func unselectAll()
    func reset(clear: Bool)
    func scroll(lines: Int)
    func scrollPage(up: Bool)
}


extension TerminalWidgetEngine {
    func setRewrapOnResize(_ enabled: Bool) {}
    func viewSize(columns: Int, rows: Int) -> NSSize? { nil }

    var onPrimaryPasteRequest: (() -> Void)? { get { nil } set {} }
    func getSelectedHTML() -> String? { nil }
    var iconTitle: String? { nil }
    var localWorkingDirectory: String? { currentDirectory }
    var directoryHost: String? { nil }
    var directoryUser: String? { nil }
    var foregroundProcess: (foreground: Int32, shell: Int32)? { nil }
    var onOutput: (() -> Void)? { get { nil } set {} }
    var onRenderedOutput: (() -> Void)? { get { nil } set {} }
    var onPendingOutputChange: ((Bool) -> Void)? { get { nil } set {} }
    var onApplicationNotification: ((String, String) -> Void)? { get { nil } set {} }
    var onShellSignal: ((ShellSignalParser.Signal) -> Void)? { get { nil } set {} }
    var onRawInput: ((Data) -> Void)? { get { nil } set {} }
    var onKeyInput: ((NSEvent) -> Void)? { get { nil } set {} }
    var onCommittedText: ((String, NSEvent?) -> Void)? { get { nil } set {} }
    func replayCommittedText(_ text: String, key: NSEvent?) { feed(text) }
    func replayKeyInput(_ event: NSEvent) {}
    var onCustomLink: ((HyperlinkMatcher.Match) -> Void)? { get { nil } set {} }
    func configureHyperlinks(_ entries: [String]) {}
    func scrollbackData() -> Data { Data() }
    func takeTriggerText(maximumLines: Int?) -> (text: String, previousEnd: Int)? { nil }
    func recentOutputPosition() -> TerminalOutputPosition? { nil }
    func resetTriggerCursor() {}
    func navigatePrompt(forward: Bool) -> Bool { false }
    func setOverlayScrollbar(_ enabled: Bool) {}
    func setCellWidthScale(_ scale: Double) {}
    var cellWidth: CGFloat? { nil }
    func setCellHeightScale(_ scale: Double) {}
    func setTextBlinkMode(_ mode: TextBlinkMode) {}
    func setAllowsBoldText(_ allowed: Bool) {}
    func setWordCharacterExceptions(_ exceptions: String) {}
    func setAmbiguousWidth(_ width: CjkWidth) {}
    func setEncoding(_ name: String) {}
    func setEraseBindings(backspace: EraseBinding, delete: EraseBinding) {}
    func feedWireBytes(_ data: Data) { feed(data) }
    func pasteText(_ text: String) { feed(text) }
    func clearSearch() { unselectAll() }
}

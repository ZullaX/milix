import Foundation
import MilixCore

protocol TerminalWidgetEngine: TerminalEngineProtocol {
    var foregroundProcess: (foreground: Int32, shell: Int32)? { get }
    var localWorkingDirectory: String? { get }
    var directoryHost: String? { get }
    var directoryUser: String? { get }
    var onOutputBytes: ((ArraySlice<UInt8>) -> Void)? { get set }
    var onOutput: (() -> Void)? { get set }
    var onShellSignal: ((ShellSignalParser.Signal) -> Void)? { get set }
    var onRawInput: ((Data) -> Void)? { get set }
    var onResize: (() -> Void)? { get set }
    var onPasteRequest: (() -> Void)? { get set }
    func setEncoding(_ name: String)
    func feedWireBytes(_ data: Data)
    func setEraseBindings(backspace: EraseBinding, delete: EraseBinding)
    func setReadOnly(_ readOnly: Bool)
    func setOverlayScrollbar(_ enabled: Bool)
    func setCellHeightScale(_ scale: Double)
    func setBackgroundOpacity(_ opacity: Double)
    func configureDisplay(showScrollbar: Bool, boldIsBright: Bool, scrollOnInput: Bool, scrollOnOutput: Bool)
    var onCustomLink: ((HyperlinkMatcher.Match) -> Void)? { get set }
    func configureHyperlinks(_ entries: [String])
    func scrollbackData() -> Data
    func navigatePrompt(forward: Bool) -> Bool
    func pasteText(_ text: String)
    func clearSearch()
    func unselectAll()
    func reset(clear: Bool)
    func scroll(lines: Int)
    func scrollPage(up: Bool)
}


extension TerminalWidgetEngine {
    var localWorkingDirectory: String? { currentDirectory }
    var directoryHost: String? { nil }
    var directoryUser: String? { nil }
    var onOutputBytes: ((ArraySlice<UInt8>) -> Void)? { get { nil } set {} }
    var foregroundProcess: (foreground: Int32, shell: Int32)? { nil }
    var onOutput: (() -> Void)? { get { nil } set {} }
    var onShellSignal: ((ShellSignalParser.Signal) -> Void)? { get { nil } set {} }
    var onRawInput: ((Data) -> Void)? { get { nil } set {} }
    var onCustomLink: ((HyperlinkMatcher.Match) -> Void)? { get { nil } set {} }
    func configureHyperlinks(_ entries: [String]) {}
    func scrollbackData() -> Data { Data() }
    func navigatePrompt(forward: Bool) -> Bool { false }
    func setOverlayScrollbar(_ enabled: Bool) {}
    func setCellHeightScale(_ scale: Double) {}
    func setEncoding(_ name: String) {}
    func setEraseBindings(backspace: EraseBinding, delete: EraseBinding) {}
    func feedWireBytes(_ data: Data) { feed(data) }
    func pasteText(_ text: String) { feed(text) }
    func clearSearch() { unselectAll() }
}

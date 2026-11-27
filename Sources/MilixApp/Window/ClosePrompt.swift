import AppKit

enum ClosePrompt {
    typealias Presenter = (NSWindow, String, String, @escaping (Bool) -> Void) -> Void

    static func present(in window: NSWindow, title: String, message: String, completion: @escaping (Bool) -> Void) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: UIStrings.text("Cancel"))
        alert.addButton(withTitle: UIStrings.text("Close"))
        alert.beginSheetModal(for: window) { response in completion(response == .alertSecondButtonReturn) }
    }
}

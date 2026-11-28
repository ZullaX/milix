import Foundation
import MilixCore

final class ActionRouter {
    weak var window: AppWindowController?
    var applicationAction: ((String, TerminalViewController?, CommandLineParams?, String?) -> Bool)?

    init(window: AppWindowController) { self.window = window }

    @discardableResult
    func execute(actionId: String, session: SessionController? = nil, terminalUUID: String? = nil,
                 launch: CommandLineParams? = nil, parameter: String? = nil) -> Bool {
        guard let window else { return false }
        let id = actionId.replacingOccurrences(of: ".", with: "-")
        if id.hasPrefix("app-") {
            let session = session ?? window.activeSession
            let source = terminalUUID.flatMap { session?.terminal(uuid: $0) } ?? session?.activeTerminal
            return applicationAction?(id, source, launch, parameter) ?? false
        }
        if id == "terminal-profile-select" || id == "terminal-encoding-select" {
            let session = session ?? window.activeSession
            guard let target = terminalUUID.map({ session?.terminal(uuid: $0) }) ?? session?.activeTerminal,
                  let parameter else { return false }
            return id == "terminal-profile-select" ? target.chooseProfile(parameter) : target.chooseEncoding(parameter)
        }
        if let action = Self.terminalActions[id] {
            let session = session ?? window.activeSession
            guard let target = terminalUUID.flatMap({ session?.terminal(uuid: $0) }) ??
                    (terminalUUID == nil ? session?.activeTerminal : nil) else { return false }
            target.perform(action)
            return true
        }
        return window.performAction(id, session: session, terminalUUID: terminalUUID, launch: launch)
    }

    static let terminalActions: [String: TerminalAction] = [
        "terminal-find": .find, "terminal-find-next": .findNext, "terminal-find-previous": .findPrevious,
        "terminal-sync-input-override": .syncInputOverride, "terminal-detach": .detach,
        "terminal-advanced-paste": .advancedPaste,
        "terminal-select-bookmark": .bookmark, "terminal-add-bookmark": .addBookmark,
        "terminal-insert-password": .password, "terminal-insert-number": .insertNumber,
        "terminal-save": .saveScrollback, "terminal-monitor-silence": .monitorSilence,
        "terminal-next-prompt": .nextPrompt, "terminal-previous-prompt": .previousPrompt,
        "terminal-copy-as-html": .copyAsHTML, "terminal-file-browser": .fileBrowser,
        "terminal-copy": .copy, "terminal-paste": .paste, "terminal-paste-primary": .pastePrimary,
        "terminal-select-all": .selectAll, "terminal-unselect-all": .unselectAll,
        "terminal-zoom-in": .zoomIn, "terminal-zoom-out": .zoomOut, "terminal-zoom-normal": .zoomNormal,
        "terminal-reset": .reset, "terminal-reset-and-clear": .resetAndClear, "terminal-close": .close,
        "terminal-maximize": .maximize, "terminal-read-only": .readOnly, "terminal-title-style": .titleStyle,
        "terminal-layout": .editOverrides, "terminal-scroll-up": .scrollUp, "terminal-scroll-down": .scrollDown,
        "terminal-page-up": .pageUp, "terminal-page-down": .pageDown, "terminal-toggle-margin": .toggleMargin
    ]
}

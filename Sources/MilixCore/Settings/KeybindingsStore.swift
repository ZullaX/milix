// Port of: ../tilix/data/gsettings/com.gexperts.Tilix.gschema.xml (Keybindings section)
// License: MPL-2.0

import Foundation
import os

// MARK: - KeybindingsStore

/// Stores GTK-style accelerator strings (e.g. `"<Primary><Shift>t"`) for Tilix action IDs.
/// Persisted in UserDefaults under the suite `Constants.applicationID` as a `[String: String]` JSON object.
package struct KeybindingsStore {
    // MARK: - Internal state

    package static let didChange = Notification.Name("TilixKeybindingsDidChange")
    private var bindings: [String: String] = [:]
    private let defaults: UserDefaults
    private let containerKey = "keybindings"
    private let logger = Logger(subsystem: "io.github.milix.Milix", category: "KeybindingsStore")

    // MARK: - Initialization

    package init(suiteName: String? = Constants.applicationID) {
        if let suiteName, let ud = UserDefaults(suiteName: suiteName) {
            self.defaults = ud
        } else {
            self.defaults = .standard
            logger.warning("Failed to create UserDefaults with suite \(Constants.applicationID), falling back to .standard")
        }
        self.bindings = Self.defaultsForAllKeys()
        loadFromDefaults()
    }

    // MARK: - Public API

    /// Returns the accelerator string for the given action ID, or empty string if not found.
    package func shortcut(for actionId: String) -> String {
        return bindings[actionId] ?? ""
    }

    /// Sets the accelerator string for the given action ID and persists it.
    package mutating func setShortcut(_ value: String, for actionId: String) {
        bindings[actionId] = value
        saveToDefaults()
    }

    package mutating func setShortcuts(_ values: [String: String]) {
        bindings.merge(values) { _, value in value }
        saveToDefaults()
    }

    /// Resets all accelerators to their gschema defaults and persists.
    package mutating func resetToDefaults() {
        bindings = Self.defaultsForAllKeys()
        saveToDefaults()
    }

    /// Returns all action IDs with their current accelerators.
    package func allBindings() -> [String: String] {
        return bindings
    }

    // MARK: - Persistence

    private func saveToDefaults() {
        if let data = try? JSONSerialization.data(withJSONObject: bindings, options: []),
           let json = String(data: data, encoding: .utf8) {
            defaults.set(json, forKey: containerKey)
            NotificationCenter.default.post(name: Self.didChange, object: nil)
        }
    }

    private mutating func loadFromDefaults() {
        guard let json = defaults.string(forKey: containerKey),
              let data = json.data(using: .utf8),
              let dict = try? JSONSerialization.jsonObject(with: data, options: []) as? [String: String] else {
            return
        }
        bindings.merge(dict) { _, saved in saved }
    }

    // MARK: - Defaults generation

    private static func defaultsForAllKeys() -> [String: String] {
        var result: [String: String] = [:]

        // All KeybindingKey cases with their gschema defaults.
        // Empty string used when no default is specified in gschema.

        // App keys
        result[KeybindingKey.appNewWindow.rawValue] = "<Shift><Ctrl>N"
        result[KeybindingKey.appNewSession.rawValue] = "<Shift><Ctrl>T"
        result[KeybindingKey.appPreferences.rawValue] = "disabled"
        result[KeybindingKey.appShortcuts.rawValue] = "disabled"

        // Session keys
        result[KeybindingKey.sessionSynchronizeInput.rawValue] = "disabled"
        result[KeybindingKey.sessionClose.rawValue] = "<Shift><Ctrl>Q"
        result[KeybindingKey.sessionName.rawValue] = "disabled"
        result[KeybindingKey.sessionOpen.rawValue] = "<Shift><Ctrl>o"
        result[KeybindingKey.sessionSave.rawValue] = "<Shift><Ctrl>s"
        result[KeybindingKey.sessionSaveAs.rawValue] = "disabled"

        result[KeybindingKey.sessionSwitchToTerminal0.rawValue] = "<Alt>0"
        result[KeybindingKey.sessionSwitchToTerminal1.rawValue] = "<Alt>1"
        result[KeybindingKey.sessionSwitchToTerminal2.rawValue] = "<Alt>2"
        result[KeybindingKey.sessionSwitchToTerminal3.rawValue] = "<Alt>3"
        result[KeybindingKey.sessionSwitchToTerminal4.rawValue] = "<Alt>4"
        result[KeybindingKey.sessionSwitchToTerminal5.rawValue] = "<Alt>5"
        result[KeybindingKey.sessionSwitchToTerminal6.rawValue] = "<Alt>6"
        result[KeybindingKey.sessionSwitchToTerminal7.rawValue] = "<Alt>7"
        result[KeybindingKey.sessionSwitchToTerminal8.rawValue] = "<Alt>8"
        result[KeybindingKey.sessionSwitchToTerminal9.rawValue] = "<Alt>9"

        result[KeybindingKey.sessionSwitchToTerminalUp.rawValue] = "<Alt>Up"
        result[KeybindingKey.sessionSwitchToTerminalDown.rawValue] = "<Alt>Down"
        result[KeybindingKey.sessionSwitchToTerminalLeft.rawValue] = "<Alt>Left"
        result[KeybindingKey.sessionSwitchToTerminalRight.rawValue] = "<Alt>Right"

        result[KeybindingKey.sessionResizeTerminalUp.rawValue] = "<Shift><Alt>Up"
        result[KeybindingKey.sessionResizeTerminalDown.rawValue] = "<Shift><Alt>Down"
        result[KeybindingKey.sessionResizeTerminalLeft.rawValue] = "<Shift><Alt>Left"
        result[KeybindingKey.sessionResizeTerminalRight.rawValue] = "<Shift><Alt>Right"

        result[KeybindingKey.sessionAddRight.rawValue] = "<Ctrl><Alt>r"
        result[KeybindingKey.sessionAddDown.rawValue] = "<Ctrl><Alt>d"
        result[KeybindingKey.sessionAddAuto.rawValue] = "<Ctrl><Alt>a"

        // Window keys
        result[KeybindingKey.winViewSidebar.rawValue] = "F12"
        result[KeybindingKey.winSwitchToSession0.rawValue] = "<Ctrl><Alt>0"
        result[KeybindingKey.winSwitchToSession1.rawValue] = "<Ctrl><Alt>1"
        result[KeybindingKey.winSwitchToSession2.rawValue] = "<Ctrl><Alt>2"
        result[KeybindingKey.winSwitchToSession3.rawValue] = "<Ctrl><Alt>3"
        result[KeybindingKey.winSwitchToSession4.rawValue] = "<Ctrl><Alt>4"
        result[KeybindingKey.winSwitchToSession5.rawValue] = "<Ctrl><Alt>5"
        result[KeybindingKey.winSwitchToSession6.rawValue] = "<Ctrl><Alt>6"
        result[KeybindingKey.winSwitchToSession7.rawValue] = "<Ctrl><Alt>7"
        result[KeybindingKey.winSwitchToSession8.rawValue] = "<Ctrl><Alt>8"
        result[KeybindingKey.winSwitchToSession9.rawValue] = "<Ctrl><Alt>9"

        result[KeybindingKey.winSwitchToNextSession.rawValue] = "<Ctrl>Page_Down"
        result[KeybindingKey.winSwitchToPreviousSession.rawValue] = "<Ctrl>Page_Up"
        result[KeybindingKey.winReorderPreviousSession.rawValue] = "<Ctrl><Shift>Page_Up"
        result[KeybindingKey.winReorderNextSession.rawValue] = "<Ctrl><Shift>Page_Down"
        result[KeybindingKey.winFullscreen.rawValue] = "F11"

        // Terminal switching
        result[KeybindingKey.sessionSwitchToNextTerminal.rawValue] = "<Ctrl>Tab"
        result[KeybindingKey.sessionSwitchToPreviousTerminal.rawValue] = "<Ctrl><Shift>Tab"

        // Terminal find/expand
        result[KeybindingKey.terminalFind.rawValue] = "<Ctrl><Shift>f"
        result[KeybindingKey.terminalFindNext.rawValue] = "<Ctrl><Shift>g"
        result[KeybindingKey.terminalFindPrevious.rawValue] = "<Ctrl><Shift>h"
        result[KeybindingKey.terminalLayout.rawValue] = "disabled"

        // Terminal control
        result[KeybindingKey.terminalClose.rawValue] = "<Shift><Ctrl>W"
        result[KeybindingKey.terminalMaximize.rawValue] = "<Shift><Ctrl>X"
        result[KeybindingKey.terminalProfilePreference.rawValue] = "disabled"
        result[KeybindingKey.terminalReadOnly.rawValue] = "disabled"
        result[KeybindingKey.terminalReset.rawValue] = "disabled"
        result[KeybindingKey.terminalResetAndClear.rawValue] = "disabled"

        // Terminal clipboard
        result[KeybindingKey.terminalCopy.rawValue] = "<Ctrl><Shift>c"
        result[KeybindingKey.terminalCopyAsHtml.rawValue] = "disabled"
        result[KeybindingKey.terminalPaste.rawValue] = "<Ctrl><Shift>v"
        result[KeybindingKey.terminalPastePrimary.rawValue] = "<Shift>Insert"
        result[KeybindingKey.terminalAdvancedPaste.rawValue] = "disabled"

        // Terminal selection
        result[KeybindingKey.terminalSelectAll.rawValue] = "<Ctrl><Shift>a"
        result[KeybindingKey.terminalUnselectAll.rawValue] = "disabled"

        // Terminal zoom
        result[KeybindingKey.terminalZoomIn.rawValue] = "<Ctrl>plus"
        result[KeybindingKey.terminalZoomOut.rawValue] = "<Ctrl>minus"
        result[KeybindingKey.terminalZoomNormal.rawValue] = "<Ctrl>0"

        // Terminal other
        result[KeybindingKey.terminalSave.rawValue] = "disabled"
        result[KeybindingKey.terminalInsertNumber.rawValue] = "disabled"
        result[KeybindingKey.terminalInsertPassword.rawValue] = "disabled"
        result[KeybindingKey.terminalTitleStyle.rawValue] = "disabled"
        result[KeybindingKey.terminalSelectBookmark.rawValue] = "<Ctrl><Shift>b"
        result[KeybindingKey.terminalAddBookmark.rawValue] = "disabled"

        // Terminal scroll
        result[KeybindingKey.terminalScrollUp.rawValue] = "<Ctrl><Shift>Up"
        result[KeybindingKey.terminalScrollDown.rawValue] = "<Ctrl><Shift>Down"
        result[KeybindingKey.terminalPageUp.rawValue] = "<Shift>Page_Up"
        result[KeybindingKey.terminalPageDown.rawValue] = "<Shift>Page_Down"

        // Terminal monitoring
        result[KeybindingKey.terminalMonitorSilence.rawValue] = "disabled"
        result[KeybindingKey.terminalSyncInputOverride.rawValue] = "disabled"
        result[KeybindingKey.terminalFileBrowser.rawValue] = "disabled"

        // Prompt navigation
        result[KeybindingKey.terminalNextPrompt.rawValue] = "disabled"
        result[KeybindingKey.terminalPreviousPrompt.rawValue] = "disabled"

        // Margin toggle
        result[KeybindingKey.terminalToggleMargin.rawValue] = "<Ctrl><Alt>m"

        // Nautilus extension
        result[KeybindingKey.nautilusOpen.rawValue] = "<Ctrl><Alt>t"

        return result
    }
}

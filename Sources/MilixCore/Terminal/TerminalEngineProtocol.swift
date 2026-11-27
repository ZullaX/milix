// Sources/MilixCore/Terminal/TerminalEngineProtocol.swift
// License: MPL-2.0

import Foundation
import AppKit

/// Protocol for terminal engine implementations.
///
/// All UI-facing code (profiles, splits, etc.) talks exclusively to this
/// protocol, never to SwiftTerm directly. `SwiftTermEngine` (M03c) and
/// any future back-ends must conform to this contract.
public protocol TerminalEngineProtocol: AnyObject {

    // MARK: - Embedding

    /// The NSView backing this terminal for embedding in NSWindow/NSSplitView.
    var view: NSView { get }

    /// Opaque identifier for this terminal instance (used by tiling/session).
    var uuid: String { get }

    // MARK: - Lifecycle

    /// Spawn a new process inside the terminal.
    ///
    /// - Parameters:
    ///   - command: Arguments for the process (argv). The first element is
    ///     the executable path. For a login shell use `["/bin/zsh", "-l"]`.
    ///   - workingDirectory: Working directory for the process, or `nil` for
    ///     the user's home directory.
    ///   - environment: Environment variable overrides. Required keys when
    ///     using SwiftTerm:
    ///     - `TERM` → `"xterm-256color"`
    ///     - `COLORTERM` → `"truecolor"`
    ///     - `LANG` → locale string (e.g. `"en_US.UTF-8"`)
    ///
    /// - Throws: If a process is already running or spawn parameters are invalid.
    func spawn(command: [String], workingDirectory: String?, environment: [String: String]) throws

    /// Terminate the child process and clean up resources.
    func terminate()

    // MARK: - I/O

    /// Feed a UTF-8 text string to the child process (≈ VTE feedChild).
    func feed(_ text: String)

    /// Feed raw bytes to the child process.
    func feed(_ data: Data)

    // MARK: - Sizing

    /// Set the terminal grid size (columns × rows).
    func setSize(columns: Int, rows: Int)

    /// Current column count.
    var columns: Int { get }

    /// Current row count.
    var rows: Int { get }

    // MARK: - State

    /// Whether a child process is currently running.
    var isRunning: Bool { get }

    /// Last known window title (OSC 0 / OSC 2), nil if never set.
    var windowTitle: String? { get }

    /// Current working directory reported via OSC 7, nil if unavailable.
    var currentDirectory: String? { get }

    /// Best-effort busy indicator (e.g. a long-running foreground job).
    var isBusy: Bool { get }

    // MARK: - Appearance

    /// Apply a color palette to the terminal.
    func applyPalette(_ palette: TerminalColorPalette)

    /// Set the terminal font.
    func setFont(_ font: NSFont)

    /// Set the cursor shape — uses existing `CursorShape` from SettingsKeys.
    func setCursorShape(_ shape: CursorShape)

    /// Set cursor blink mode — uses existing `CursorBlinkMode` from SettingsKeys.
    func setCursorBlink(_ mode: CursorBlinkMode)

    /// Configure scrollback buffer size (0 = unlimited).
    func setScrollbackLines(_ lines: Int)

    // MARK: - Scroll

    /// Scroll the viewport to the bottom.
    func scrollToBottom()

    // MARK: - Selection / Clipboard

    func copySelectionToPasteboard()
    func pasteFromPasteboard()
    func selectAll()

    /// Whether there is currently a text selection.
    var hasSelection: Bool { get }

    /// Returns the selected text, or `nil` if nothing is selected.
    func getSelectedText() -> String?

    // MARK: - Search

    /// Find the next match for the given query.
    ///
    /// Returns `true` if a match was found. Stubs return `false` until M09.
    func findNext(_ query: TerminalSearchQuery) -> Bool

    /// Find the previous match for the given query.
    func findPrevious(_ query: TerminalSearchQuery) -> Bool

    // MARK: - Events (Callbacks)

    /// Fired when the window title changes (OSC 0 / OSC 2).
    var onTitleChange: ((String) -> Void)? { get set }

    /// Fired when the working directory changes (OSC 7).
    var onDirectoryChange: ((String) -> Void)? { get set }

    /// Fired when the bell character (BEL/0x07) is received.
    var onBell: (() -> Void)? { get set }

    /// Fired when the child process exits with the given status code.
    var onExit: ((Int32) -> Void)? { get set }

    /// Fired when the user commits text (e.g. pressing Enter).
    /// Used for synchronous input in M10.
    var onCommit: ((String) -> Void)? { get set }

    /// Fired when the text selection changes.
    var onSelectionChanged: (() -> Void)? { get set }
}

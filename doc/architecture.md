# Milix architecture

## Module boundaries

- [MilixCore](../Sources/MilixCore/) owns models, preferences, CLI parsing, profile selection, and data formats. Its model and serialization tests run independently of windows.
- [Milix](../Sources/MilixApp/) connects AppKit, MilixCore, and SwiftTerm. It owns windows, focus, menus, the PTY lifecycle, and macOS integrations.
- [SwiftTerm](../Vendor/SwiftTerm/README.md) is a vendored Swift package. Milix patches it to control reflow separately from scrollback and calculate grid size using current cell metrics.
- [MilixUpdater](../Sources/MilixUpdater/) loads the bundled Sparkle framework in update-enabled builds and supplies the update menu item.
- [MilixTests](../Tests/MilixTests/) covers models and live scenarios. Some tests use AppKit, a PTY, the system pasteboard, or Keychain.

## Startup and routing

1. [MilixApp.main](../Sources/MilixApp/AppDelegate.swift) reads [CommandLineParams](../Sources/MilixCore/App/CommandLineParams.swift).
2. [SingleInstanceCoordinator](../Sources/MilixCore/App/SingleInstanceCoordinator.swift) identifies the process that owns a group and forwards subsequent invocations to it. Use `--group` to isolate an instance during debugging.
3. `AppDelegate.handleLaunch` handles CLI launches, documents, and Finder directories. [ActionRouter](../Sources/MilixApp/App/ActionRouter.swift) dispatches named actions to the application, window, or terminal.
4. [AppWindowController](../Sources/MilixApp/Window/AppWindowController.swift) manages windows, session lists, sidebars, tabs, menus, and closing. [QuakeController](../Sources/MilixApp/Window/QuakeController.swift) owns the separate drop-down window.

Verify new actions through their UI entry points and through `--action` when supported. See the [localization guide](localization.md) for user-facing labels.

## Windows, sessions, panes, and PTYs

- [SessionController](../Sources/MilixApp/Session/SessionController.swift) owns the split tree and terminals, tracks focus, and forwards synchronized input. [SplitNode](../Sources/MilixCore/Session/SplitNode.swift) represents the tree. [SessionLayoutView](../Sources/MilixApp/Session/SessionLayoutView.swift) lays out its panes.
- [TerminalViewController](../Sources/MilixApp/Terminal/TerminalViewController.swift) applies the profile, starts the shell or command, and handles `close`, `restart`, and `hold`. [TerminalChromeView](../Sources/MilixApp/Terminal/TerminalChromeView.swift) owns the header, search, status, and broadcast toggle.
- [TerminalWidgetEngine](../Sources/MilixApp/Terminal/TerminalWidgetEngine.swift) adds an AppKit interface to [TerminalEngineProtocol](../Sources/MilixCore/Terminal/TerminalEngineProtocol.swift). [SwiftTermEngine](../Sources/MilixApp/Terminal/SwiftTermEngine.swift) connects the emulator, renderer, and PTY. It handles bytes, encodings, escape sequences, and grid sizing.
- Live drags transfer panes or sessions with their PTYs. Opening a document restores the layout and starts new terminal processes.

## Related flows

- [SidebarViewController](../Sources/MilixApp/Window/SidebarViewController.swift) overlays the session switcher on the terminal. A window timer coalesces thumbnail updates. `SessionController.captureThumbnail` uses the SwiftTerm renderer to draw cells.
- Synchronized input is scoped to a session. Each pane controls its participation. `TerminalViewController.broadcast` sends input, with eligibility checked by the session and recipient. Copies go directly to each recipient PTY to avoid loops.
- [LiveSessionDragWindow](../Sources/MilixApp/Session/LiveSessionDragWindow.swift) hosts the live session under the pointer once a tab leaves its bar. Milix selects the target using system hit testing. [SessionDragCoordinator](../Sources/MilixApp/Session/SessionDragCoordinator.swift) and [SessionDragPreview](../Sources/MilixApp/Session/SessionDragPreview.swift) supply data and snapshots for other drags. Verify ownership and focus after a drop or cancellation.
- [AppSettings](../Sources/MilixCore/Settings/AppSettings.swift) and [KeybindingsStore](../Sources/MilixCore/Settings/KeybindingsStore.swift) use UserDefaults. [ProfileStore](../Sources/MilixCore/Settings/ProfileStore.swift) uses Application Support. Terminals resolve system colors against their window appearance and apply explicit profile colors separately.
- [SessionFileService](../Sources/MilixCore/Session/SessionFileService.swift) handles open, save, and recent files. [SessionSerializer](../Sources/MilixCore/Session/SessionSerializer.swift) encodes `.tilix` JSON. The [fixtures](../Tests/Fixtures/) include an older file format.

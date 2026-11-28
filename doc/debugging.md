# Debugging

Run commands from the repository root. GUI tests need an active macOS desktop session.

## Launch and test

```bash
swift run Milix --group debug --preferences
swift test
TILIX_RUN_APPKIT_SMOKE=1 TILIX_TEST_DISPLAY=builtin swift test
```

`TILIX_TEST_DISPLAY` accepts `builtin`, a display name, or its numeric ID. Test windows move to that screen without changing the system's primary display. `--group` isolates launch routing from other running Milix instances. Run `swift run Milix --help` to list CLI options.

### Target a terminal by UUID

Run `printf '%s\n' "$TILIX_ID"` in the pane and pass the result to Milix. If the running instance uses `--group`, supply that same group.

```bash
swift run Milix --action terminal-read-only --terminal-uuid "$uuid"
```

The action searches all windows and sessions in the selected instance. Add `--focus-window` to raise the pane's window. The Tilix spelling `--terminalUUID` is also supported.

A forwarded `--action` waits for acknowledgment. Status `0` means the action succeeded. An unknown pane or routing failure returns `1` with a reason on standard error. A child command's status is available in its PTY.

### Targeted tests

```bash
swift test --filter TerminalIntegrationTests.testLivePTYDecodesANSI256AndTrueColor
swift test --filter TerminalIntegrationTests.testScrollbarRepresentsEachPanesHistory
TILIX_RUN_APPKIT_SMOKE=1 TILIX_TEST_DISPLAY=builtin swift test --filter AppWindowIntegrationTests
TILIX_RUN_APPKIT_SMOKE=1 TILIX_TEST_DISPLAY=builtin swift test --filter SessionFileIntegrationTests
TILIX_RUN_APPKIT_SMOKE=1 TILIX_TEST_DISPLAY=builtin swift test --filter QuakeIntegrationTests
swift test --filter InstallerCleanupTests
```

The Quake test named `testQuakeAppearsInAnActualFullScreenSpace` temporarily puts a test window in full screen. Enable it with `TILIX_RUN_FULLSCREEN_SMOKE=1` in an interactive session.

If `htop` is installed, run this live PTY color check:

```bash
NO_COLOR=1 TILIX_TEST_HTOP="$(command -v htop)" swift test \
  --filter TerminalIntegrationTests.testHtopProducesColoredCellsInNewPTY
```

Set `TILIX_RUN_KEYCHAIN_SMOKE=1` for Keychain tests. The end-to-end password insertion test also needs `TILIX_RUN_APPKIT_SMOKE=1`. Check XCTest's report for skipped tests.

## Reproduce common symptoms

- **Incorrect input or paste.** Run `od -An -tx1` in the pane. Trace the input from AppKit through `SwiftTermEngine` to the PTY, and check encoding and read-only mode.
- **Monochrome htop.** Check `TERM`, `COLORTERM`, and `NO_COLOR` in the affected pane. Milix drops inherited `NO_COLOR` when spawning a PTY. The shell or command may set it again.
- **White background in a dark window.** Check **Use theme colors** in the profile and compare the resolved colors in `TerminalViewController.applyColors` against the window appearance. `TerminalAppearanceTests` covers theme changes.
- **Missing scrollbar.** Check the profile, active buffer, and output volume. Run `seq 500` in one pane and compare it with its neighbor. Full-screen programs in the alternate buffer may have no scrollback.
- **Empty thumbnail or changing geometry.** Open the sidebar and compare `stty size` before and after. Check thumbnail text pixels independently of background colors. See `AppWindowIntegrationTests`.
- **Some panes miss synchronized input.** Check the session toggle, each pane's participation, and read-only state. `echo "$TILIX_ID"` identifies each recipient PTY.
- **Drag or restore failure.** Record whether the session moved live or was loaded from a file. Check PID and focus for live moves. Check the split tree, directory, and profile for restored sessions.
- **Quake shortcut failure.** Check global registration and conflicts with other apps. Test from another application and across Spaces.

Use this command to compare basic ANSI, indexed color, and true color:

```bash
printf '\033[31mANSI\033[0m \033[38;5;202m256\033[0m \033[38;2;80;190;255mRGB\033[0m\n'
```

For startup, Finder Services, and file associations, verify the [packaged app](releasing.md#build). Its `Info.plist` registers the services and document types.

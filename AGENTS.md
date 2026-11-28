# Milix

Milix is a native macOS terminal built with Swift, AppKit, and SwiftTerm. The Swift package and Git repository share the same root.

- Start with the [documentation index](doc/README.md) and [architecture guide](doc/architecture.md). They point to the entry points for windows, sessions, terminals, and storage.
- Reproduce issues using the [debugging guide](doc/debugging.md). Record whether verification exercised the model, a live PTY, AppKit, or the installed bundle.
- When changing session files, settings, or profiles, verify that existing data still loads. Test AppKit changes in a real window.
- Follow the [release guide](doc/releasing.md) for releases and [localization guide](doc/localization.md) for interface strings.

<div align="center">
  <img src="Resources/AppIcon.png" alt="Milix app icon" width="104" height="104">
  <h1>Milix</h1>
  <p><strong>A tiling terminal for macOS</strong></p>
  <p>Split panes, organize sessions, and send input to several terminals at once.</p>
  <p><a href="https://github.com/ZullaX/milix/releases/latest/download/Milix-arm64.dmg">Download for Apple Silicon</a> · <a href="https://github.com/ZullaX/milix/releases/latest/download/Milix-x86_64.dmg">Download for Intel</a> · <a href="https://github.com/ZullaX/milix/releases">Releases</a></p>
  <p><a href="doc/readme/de.md">Deutsch</a> · <a href="doc/readme/es.md">Español</a> · <a href="doc/readme/fr.md">Français</a> · <a href="doc/readme/it.md">Italiano</a> · <a href="doc/readme/pl.md">Polski</a> · <a href="doc/readme/pt-BR.md">Português</a> · <a href="doc/readme/ru.md">Русский</a> · <a href="doc/readme/zh-Hans.md">简体中文</a> · <a href="doc/readme/ja.md">日本語</a> · <a href="doc/readme/ko.md">한국어</a></p>
</div>

Milix is an independent macOS reimplementation of [Tilix for Linux](https://github.com/gnunn1/tilix), built with Swift, AppKit, and [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm).

## Install

Milix requires **macOS 13 or later**. Download the DMG for your Mac, open it, and drag Milix into **Applications**. If the disk image is still mounted the first time you open the installed app, Milix can eject it and move the installer to the Trash.

Install **v0.2.2 or later** once from a DMG to enable Sparkle. After that, choose **Milix → Check for Updates…** or opt into automatic installation on quit. Public builds are ad hoc signed. Gatekeeper behavior depends on your Mac’s security settings. [Apple’s guide to opening apps safely](https://support.apple.com/en-us/102445)

The interface starts in English. Change it under **Milix → Preferences → Appearance → Language**, then restart Milix.

## Features

- Split terminals horizontally or vertically, drag panes and tabs between windows, and switch sessions using tabs or sidebar thumbnails.
- Broadcast input to a session, with a participation toggle on each pane.
- Configure shells, fonts, palettes, transparency, and fixed grids per pane. Import or export Tilix color schemes in JSON.
- Save layouts as `.tilix` documents and reopen them from Finder or the File menu.
- Open the drop-down terminal with a global shortcut or launch Milix in a Finder folder using **Open in Milix**.
- Search scrollback, use bookmarks and advanced paste, and insert passwords from Keychain.

## Build and contribute

Use Xcode and Swift 6.

```bash
git clone https://github.com/ZullaX/milix.git
cd milix
swift run Milix
swift test
./scripts/build_dmg.sh
```

The DMG is written to `dist/`. Use `./scripts/build_app.sh` to build only the app. See the [documentation index](doc/README.md) for development or the [localization guide](doc/localization.md) to contribute a translation.

## License and credits

[ZullaX](https://github.com/ZullaX) maintains Milix for macOS. Gerald Nunn and contributors created the original Tilix for Linux. Milix is available under the [MPL‑2.0](LICENSE). See [credits](CREDITS.md) and [icon notices](Resources/AppIcon.LICENSE).

# MODULE_MAP — Linux D → Swift

Ориентир для file-by-file порта. Пути Linux от корня репозитория `tilix/`. Swift — целевые модули в `tilix_for_mac/Sources/`.

## Приложение / окно / сессия

| Linux | Swift (цель) | Веха |
|---|---|---|
| `source/app.d` | `MilixApp` / `main` | M01, M07 |
| `source/gx/tilix/application.d` | `App/MilixApp.swift`, `NewInstanceModeHandler`, `SingleInstanceCoordinator` | M07 |
| `source/gx/tilix/cmdparams.d` | `App/CommandLineParams.swift` | M07 |
| `source/gx/tilix/appwindow.d` | `Window/AppWindowController.swift` | M06, M11 |
| `source/gx/tilix/session.d` | `Session/SessionController.swift`, `SplitNode.swift`, `SessionSerializer.swift` | M05, M10 |
| `source/gx/tilix/sidebar.d` | `Window/SidebarViewController.swift` | M06 |
| `source/gx/tilix/closedialog.d` | `Window/ClosePrompt.swift` | M06 |
| `source/gx/tilix/customtitle.d` | `Window/WindowTitleController.swift` + terminal title bar | M04, M06 |
| `source/gx/tilix/shortcuts.d` | `Shortcuts/ShortcutManager.swift`, `ShortcutsWindowController.swift` | M07 |

## Терминал

| Linux | Swift | Веха |
|---|---|---|
| `source/gx/tilix/terminal/terminal.d` | `Terminal/TerminalViewController.swift` | M04+ |
| `source/gx/tilix/terminal/exvte.d` | часть `SwiftTermEngine` / features | M03 |
| `source/gx/gtk/vte.d` | `TerminalFeatures.swift` | M03 |
| `source/gx/tilix/terminal/actions.d` | `TerminalActionHandler` / ActionRouter ids | M04, M07 |
| `source/gx/tilix/terminal/search.d` | `SearchBarView.swift` | M09 |
| `source/gx/tilix/terminal/advpaste.d` | `AdvancedPaste*.swift` | M09 |
| `source/gx/tilix/terminal/regex.d` | `HyperlinkMatcher.swift` | M09 |
| `source/gx/tilix/terminal/password.d` | `PasswordStore` + picker | M09 |
| `source/gx/tilix/terminal/monitor.d` | `ProcessMonitor.swift` | M11 |
| `source/gx/tilix/terminal/activeprocess.d` | `ActiveProcessTracker.swift` | M11 |
| `source/gx/tilix/terminal/layout.d` | layout dialog (terminal) | M09 |
| `source/gx/tilix/terminal/util.d` | `Terminal/Util.swift` | M04 |

## Настройки / профили / схемы

| Linux | Swift | Веха |
|---|---|---|
| `source/gx/tilix/preferences.d` | `Settings/*`, `ProfileStore` | M02 |
| `data/gsettings/com.gexperts.Tilix.gschema.xml` | `SettingsKeys.swift` defaults | M02 |
| `source/gx/tilix/colorschemes.d` | `ColorSchemeStore.swift` | M02 |
| `data/schemes/*.json` | `Resources/schemes` | M01 |
| `source/gx/tilix/prefeditor/prefdialog.d` | `PreferencesWindowController` | M08 |
| `source/gx/tilix/prefeditor/profileeditor.d` | `ProfileEditorViewController` | M08 |
| `source/gx/tilix/prefeditor/advdialog.d` | advanced prefs dialogs | M08 |
| `source/gx/tilix/prefeditor/titleeditor.d` | title template UI | M08 |
| `source/gx/tilix/prefeditor/common.d` | prefs shared widgets | M08 |
| `source/gx/tilix/prefeditor/bookmarkeditor.d` | bookmarks in prefs if any | M09 |
| `source/gx/tilix/encoding.d` | encodings list helper | M04, M08 |

## Bookmarks / secret / util

| Linux | Swift | Веха |
|---|---|---|
| `source/gx/tilix/bookmark/manager.d` | `BookmarkManager.swift` | M09 |
| `source/gx/tilix/bookmark/bmeditor.d` | `BookmarkEditor.swift` | M09 |
| `source/gx/tilix/bookmark/bmchooser.d` | `BookmarkChooser.swift` | M09 |
| `source/gx/tilix/bookmark/bmtreeview.d` | tree UI | M09 |
| `source/secret/*.d`, `secretc/*` | `PasswordStore` (Keychain) | M09 |
| `source/gx/tilix/constants.d` | `Constants.swift` | M01, M02 |
| `source/gx/tilix/common.d` | shared protocols/helpers | M04–M06 |
| `source/gx/util/*.d` | `Util/*` | by need |
| `source/gx/i18n/l10n.d` | String Catalog | M12 |
| `source/gx/gtk/*` | **не портировать виджеты**; только полезную логику (color parse, threads→Dispatch) | M03–M04 |
| `source/x11/*` | **не портировать**; Quake через AppKit | M11 |

## Данные / ресурсы

| Linux | Swift | Веха |
|---|---|---|
| `data/resources/ui/shortcuts.ui` | Shortcuts window labels | M07, M08 |
| `data/resources/css/*` | AppKit appearance / asset catalog (не GTK CSS) | M06, M08 |
| `data/resources/icons/**` | Assets | M01, M12 |
| `po/*.po` | Localizable strings | M12 |
| `data/dbus/*`, `data/nautilus/*` | N/A или Finder Services | M12 optional |

## Замена инфраструктуры

| Linux dependency | macOS replacement |
|---|---|
| GTK 3 + GtkD | AppKit (+ SwiftUI only in Preferences) |
| VTE | SwiftTerm via `TerminalEngineProtocol` |
| GSettings/dconf | UserDefaults + JSON profiles |
| libsecret | Keychain |
| GApplication single-instance | DistributedNotification / URL / socket |
| gettext | String Catalog / `.strings` |
| X11 | NSScreen + NSPanel |

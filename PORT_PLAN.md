# Tilix for Mac — полный порт (D/GTK/VTE → Swift/AppKit/SwiftTerm)

Документ — **главный оркестратор**. Слабая модель берёт **одну веху за раз** из `milestones/`, выполняет строго по чеклисту, не прыгает вперёд. Сильная модель потом ревьюит diff по критериям приёмки вехи.

## 0. Цель

Сделать **полный функциональный порт** Tilix на macOS:

| Было (Linux) | Станет (macOS) |
|---|---|
| D + GtkD | **Swift 5.9+** |
| GTK 3 Application / Window / Notebook / Paned | **AppKit** (`NSApplication`, `NSWindow`, custom split views) |
| VTE | **SwiftTerm** (`LocalProcessTerminalView` / PTY) |
| GSettings / dconf | **UserDefaults + Codable JSON** (совместимые ключи/семантика) |
| libsecret | **Keychain** |
| X11 / DBus single-instance | **NSRunningApplication + URL scheme / XPC / DistributedNotification** |
| gettext `.po` | **`.strings` / String Catalog** |

**Исходник Linux:** `../tilix/` (не менять).  
**Целевой проект:** этот каталог `tilix_for_mac/`.  
**Лицензия:** MPL-2.0 — сохранять заголовки, CREDIT, AUTHORS.

### Что значит «вся логика перенесена»

1. Поведение фич Tilix 1.9.x повторено (см. parity-матрицу в конце).
2. Код **переписан на Swift**, а не обёрнут через GTK/VTE на Mac.
3. Имена сущностей и структура модулей **зеркалят** `gx.tilix.*`, чтобы ревью можно было делать file-by-file.
4. Формат сохранения сессий (JSON tree) **совместим** с Linux Tilix session files, где это возможно.
5. Ключи настроек и профилей совпадают по смыслу с `com.gexperts.Tilix.*` (имена camelCase в Swift, rawValue = исходный ключ).

### Что НЕ делать

- Не тащить GtkD / VTE / X11 на Mac «как есть».
- Не переписывать ядро эмулятора терминала с нуля — использовать **SwiftTerm** как замену VTE.
- Не начинать UI-полиш до зелёных acceptance criteria текущей вехи.
- Не коммитить секреты, не трогать `../tilix` без явной просьбы.

---

## 1. Карта исходного проекта (инвентарь)

Объём логики Tilix (только `gx/tilix`, без X11/secret wrappers): **~20.8k LOC D**.

| Файл Linux | LOC | Роль | Вехи |
|---|---:|---|---|
| `source/gx/tilix/terminal/terminal.d` | 4672 | Обёртка VTE + actions + DnD + titles + paste + profiles | M04, M05, M09, M10 |
| `source/gx/tilix/appwindow.d` | 2278 | Окно, сессии, tabs/sidebar, quake UI, window actions | M06, M07, M11 |
| `source/gx/tilix/session.d` | 1930 | Дерево сплитов, serialize/deserialize, sync input routing | M05, M10 |
| `source/gx/tilix/prefeditor/prefdialog.d` | 1686 | Окно Preferences | M08 |
| `source/gx/tilix/prefeditor/profileeditor.d` | 1443 | Редактор профиля | M08 |
| `source/gx/tilix/application.d` | 928 | App lifecycle, CLI, single-instance, shortcuts load | M07 |
| `source/gx/tilix/sidebar.d` | 713 | Sidebar сессий | M06 |
| `source/gx/tilix/bookmark/manager.d` | 706 | Закладки | M09 |
| `source/gx/tilix/preferences.d` | 557 | Константы GSettings + ProfileManager | M02 |
| `source/gx/tilix/terminal/regex.d` | 540 | Hyperlinks / regex matches | M09 |
| `source/gx/tilix/terminal/password.d` | 516 | Пароли (secret service) | M09 |
| `data/gsettings/com.gexperts.Tilix.gschema.xml` | — | Схема настроек (~все ключи) | M02, M08 |
| `data/schemes/*.json` | — | Цветовые схемы | M02 |
| `po/*.po` | — | Локализации | M12 |

Остальные файлы (`search`, `advpaste`, `monitor`, `activeprocess`, `colorschemes`, `cmdparams`, `closedialog`, `customtitle`, `shortcuts`, editors закладок и т.д.) переносятся в указанных вехах.

---

## 2. Целевая архитектура Swift

```
tilix_for_mac/
├── PORT_PLAN.md                          ← этот файл
├── milestones/M01_…–M12_….md             ← детальные расписания
├── Package.swift                         ← или Xcode project (см. M01)
├── Sources/
│   └── Tilix/
│       ├── App/
│       │   ├── main.swift / MilixApp.swift          ← application.d
│       │   ├── CommandLineParams.swift              ← cmdparams.d
│       │   └── AppDelegate.swift
│       ├── Constants/
│       │   └── Constants.swift                      ← constants.d
│       ├── Settings/
│       │   ├── SettingsKeys.swift                   ← preferences.d keys
│       │   ├── AppSettings.swift
│       │   ├── Profile.swift / ProfileStore.swift   ← ProfileManager
│       │   └── KeybindingsStore.swift
│       ├── ColorSchemes/
│       │   └── ColorScheme.swift / ColorSchemeStore.swift
│       ├── Terminal/
│       │   ├── TerminalViewController.swift         ← terminal.d (UI+logic)
│       │   ├── TerminalEngine.swift                 ← адаптер SwiftTerm≈VTE
│       │   ├── TerminalActions.swift
│       │   ├── SearchController.swift
│       │   ├── AdvancedPaste.swift
│       │   ├── HyperlinkMatcher.swift               ← regex.d
│       │   ├── PasswordManager.swift                ← password.d + Keychain
│       │   ├── ProcessMonitor.swift
│       │   └── ActiveProcess.swift
│       ├── Session/
│       │   ├── SessionController.swift              ← session.d
│       │   ├── SplitNode.swift                      ← дерево Paned
│       │   └── SessionSerializer.swift              ← JSON layout
│       ├── Window/
│       │   ├── AppWindowController.swift            ← appwindow.d
│       │   ├── SessionTabBar.swift
│       │   ├── SidebarController.swift              ← sidebar.d
│       │   └── QuakeController.swift
│       ├── Preferences/
│       │   ├── PreferencesWindowController.swift
│       │   └── ProfileEditorViewController.swift
│       ├── Bookmarks/
│       │   └── BookmarkManager.swift …
│       ├── Shortcuts/
│       │   └── ShortcutManager.swift
│       ├── Platform/
│       │   ├── Clipboard.swift
│       │   ├── Notifications.swift
│       │   ├── Paths.swift
│       │   └── SingleInstance.swift
│       └── Util/
│           └── …                                    ← gx/util, gx/gtk helpers (логика)
├── Resources/
│   ├── schemes/                                     ← копия data/schemes
│   ├── Icons/
│   ├── Localizable.xcstrings
│   └── Defaults.plist
└── Tests/
    └── MilixTests/
```

### Слои (строго соблюдать)

1. **Domain** — модели без AppKit (Profile, SplitNode, SessionDocument, Settings).
2. **Engine** — SwiftTerm / PTY, без знания о tiling UI.
3. **Feature controllers** — Session / Terminal / Window (порт логики D-классов).
4. **App shell** — NSApplication, меню, CLI, quake hotkey.

Слабая модель: если тянет AppKit в Domain — стоп, рефакторить.

---

## 3. Правила порта для слабой модели (обязательны)

### 3.1 Процесс на каждую веху

1. Прочитать **только** `milestones/MXX_….md` + этот `PORT_PLAN.md` §0–3.
2. Прочитать указанные Linux-файлы (пути относительные от `tilix_for_mac/`: `../tilix/...`).
3. Создать/изменить **только** файлы из списка «Target» вехи.
4. Для каждого публичного метода/действия D-класса — найти Swift-аналог или явно пометить `// TODO(parity): ...` с ссылкой на строку/символ Linux.
5. Написать unit-тесты там, где веха требует (сериализация, settings, split tree — обязательно).
6. Прогнать `swift test` / собрать Xcode scheme Debug.
7. Заполнить `milestones/_STATUS.md` (создать при M01): чеклист Done / Blocked.
8. **Не** начинать следующую веху.

### 3.2 Сопоставление типов

| D / GTK | Swift |
|---|---|
| `class Foo` | `final class Foo` (reference semantics как в GTK) |
| `interface` / mixin signals | `protocol` + `NotificationCenter` / closures / Combine |
| `GSettings` | `AppSettings` (UserDefaults) |
| `SimpleAction` + `GActionMap` | `NSMenuItem` + `ShortcutManager` + методы `@objc` |
| `GtkPaned` | `NSSplitView` **или** своё дерево `SplitNode` + layout view (предпочтительно своё дерево — проще serialize) |
| `GtkNotebook` | `NSTabView` / кастомный tab bar |
| `VTerminal` / VTE | `TerminalEngine` поверх SwiftTerm |
| `JSONValue` (std.json) | `Codable` / `JSONEncoder` |
| `uuid` strings | `UUID` но **хранить как string** как в Tilix |
| gettext `_("…")` | `String(localized:)` |
| `GdkAtom` clipboard | `NSPasteboard` |
| libsecret | Keychain (`Security` framework) |

### 3.3 Именование

- Файлы Swift: `UpperCamelCase.swift`.
- Ключи настроек: `enum SettingsKey: String` где `rawValue` = ключ из gschema (`"quake-height-percent"`).
- Actions: сохранить string id (`"session-add-right"`, `"terminal-copy"`…).
- Комментарий в шапке каждого портированного файла:

```swift
// Port of: ../tilix/source/gx/tilix/session.d
// License: MPL-2.0
```

### 3.4 Definition of Done (глобально)

Веха Done только если:

- [ ] Все пункты Acceptance Criteria в MD вехи отмечены.
- [ ] Сборка без ошибок.
- [ ] Нет «заглушек», скрывающих отсутствие логики (кроме явно разрешённых `TODO(parity)` в более поздних вехах).
- [ ] Добавлена/обновлена запись в `milestones/_STATUS.md`.
- [ ] Краткий `NOTES.md` в корне вехи-результата не нужен — писать в `_STATUS.md`.

---

## 4. Веха → файл расписания

| ID | Название | Файл | Зависимости | Оценка сложности |
|---|---|---|---|---|
| **M01** | Каркас Xcode/SPM, структура, STATUS, копирование assets | [milestones/M01_scaffold.md](milestones/M01_scaffold.md) | — | S |
| **M02** | Constants, Settings, Profiles, ColorSchemes (домен) | [milestones/M02_settings_profiles.md](milestones/M02_settings_profiles.md) | M01 | M |
| **M03** | TerminalEngine (SwiftTerm ≈ VTE) | [milestones/M03_terminal_engine.md](milestones/M03_terminal_engine.md) | M01 | M |
| **M04** | TerminalViewController — ядро terminal.d | [milestones/M04_terminal_widget.md](milestones/M04_terminal_widget.md) | M02, M03 | L |
| **M05** | Session + SplitNode (tiling) | [milestones/M05_session_tiling.md](milestones/M05_session_tiling.md) | M04 | L |
| **M06** | AppWindow, tabs, sidebar | [milestones/M06_app_window.md](milestones/M06_app_window.md) | M05 | L |
| **M07** | Application, CLI, menus, shortcuts, single-instance | [milestones/M07_application_shortcuts.md](milestones/M07_application_shortcuts.md) | M06 | M |
| **M08** | Preferences UI + Profile editor | [milestones/M08_preferences_ui.md](milestones/M08_preferences_ui.md) | M02, M07 | L |
| **M09** | Search, paste, hyperlinks, bookmarks, passwords | [milestones/M09_terminal_extras.md](milestones/M09_terminal_extras.md) | M04, M08 | L |
| **M10** | Session save/load, DnD, sync input, detach | [milestones/M10_session_dnd_sync.md](milestones/M10_session_dnd_sync.md) | M05, M06 | L |
| **M11** | Quake mode, notifications, process monitor | [milestones/M11_quake_notify.md](milestones/M11_quake_notify.md) | M06, M07 | M |
| **M12** | Triggers, badges, auto-profile, i18n, packaging, parity audit | [milestones/M12_advanced_parity.md](milestones/M12_advanced_parity.md) | M09–M11 | L |

Порядок выполнения **строго M01→M12**. Параллелить нельзя, кроме независимых тестов внутри вехи.

---

## 5. Критические решения (зафиксированы — не пересогласовывать)

1. **UI framework:** AppKit first. SwiftUI допустим только внутри Preferences (M08), не для terminal/split.
2. **Tiling:** собственное дерево `SplitNode` (leaf=terminal UUID, branch=H/V + ratio), view строится из дерева. Не полагаться на вложенные `NSSplitView` как на source of truth.
3. **VTE replacement:** [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm). Все вызовы VTE в D идут через протокол `TerminalEngineProtocol`.
4. **Settings storage:** `UserDefaults` suite `com.gexperts.Tilix` + JSON файлы профилей в `~/Library/Application Support/Tilix/`.
5. **Session file format:** сохранить ключи `version`, `name`, `width`, `height`, `child`, `type`, `orientation`, `ratio`, `scaled_position`, terminal fields — см. M10.
6. **Quake:** `NSPanel` + global hotkey (библиотека `KeyboardShortcuts` или Carbon RegisterEventHotKey).
7. **Минимальный macOS:** 13.0 Ventura.
8. **Bundle ID:** `com.gexperts.Tilix` (как APPLICATION_ID).

---

## 6. Parity-матрица фич (закрывается к M12)

| # | Фича Tilix | Вехи | Статус-цель |
|---|---|---|---|
| 1 | Horizontal/vertical split | M05 | Must |
| 2 | Add right / down / auto | M05, M07 | Must |
| 3 | Resize panes (keyboard + drag) | M05 | Must |
| 4 | Close / maximize terminal | M04, M05 | Must |
| 5 | Multiple sessions (tabs) | M06 | Must |
| 6 | Session sidebar | M06 | Must |
| 7 | Sync input across terminals | M10 | Must |
| 8 | Save / load session JSON | M10 | Must |
| 9 | Custom titles + variables | M04 | Must |
| 10 | Color schemes from JSON files | M02, M08 | Must |
| 11 | Profiles + default profile | M02, M08 | Must |
| 12 | Transparency | M04 | Must |
| 13 | Background image | M04, M08 | Should |
| 14 | Quake / drop-down | M11 | Must |
| 15 | Custom hyperlinks | M09 | Must |
| 16 | Automatic profile switch | M12 | Must |
| 17 | Notifications on process complete | M11 | Should |
| 18 | Triggers | M12 | Should |
| 19 | Badges | M12 | Should |
| 20 | Bookmarks | M09 | Must |
| 21 | Password manager insert | M09 | Must |
| 22 | Search find next/prev | M09 | Must |
| 23 | Advanced paste / unsafe paste | M09 | Must |
| 24 | Copy on select, zoom, read-only, reset | M04 | Must |
| 25 | Full keybindings customization | M07, M08 | Must |
| 26 | CLI flags (`-w`, `-s`, `-q`, profile, working-dir…) | M07 | Must |
| 27 | DnD rearrange / detach to window | M10 | Must |
| 28 | Focus-follow-mouse | M04 | Should |
| 29 | Encodings menu | M04 | Should |
| 30 | i18n | M12 | Should |
| 31 | Nautilus integration | — | **N/A on Mac** (заменить на Finder Services — optional M12) |

---

## 7. Инструкция ревьюеру (сильная модель)

После каждой вехи проверить:

1. Соответствие mapping-таблице в MD вехи (каждый D-символ → Swift).
2. Нет утечки GTK-идиом без адаптации.
3. Session/Profile UUID — string, стабильные.
4. Тесты на дерево сплитов и settings round-trip.
5. Запуск: окно открывается, shell живой (с M03+), сплиты работают (с M05+).

---

## 8. Быстрый старт для исполнителя

```text
1. Открыть milestones/_STATUS.md (создаётся в M01)
2. Взять первую веху со статусом Pending
3. Открыть её MD
4. Выполнить шаги 1…N по порядку
5. Отметить Acceptance Criteria
6. Обновить _STATUS.md
7. Остановиться и ждать ревью
```

**Сейчас начинать с:** [milestones/M01_scaffold.md](milestones/M01_scaffold.md)

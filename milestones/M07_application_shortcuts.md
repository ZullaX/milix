# M07 — Application lifecycle, CLI, menus, shortcuts, single-instance

**Статус:** Реализовано, на проверке интерфейса
**Зависимости:** M06  
**Цель:** порт `application.d` + `cmdparams.d` + `shortcuts.d` — полноценный macOS app: меню, single-instance поведение, CLI флаги, загрузка keybindings, ActionRouter.

---

## 1. Прочитать

| Путь | Фокус |
|---|---|
| `../tilix/source/gx/tilix/application.d` | startup, command-line, new instance modes, quake toggle hooks, preferences action |
| `../tilix/source/gx/tilix/cmdparams.d` | все CLI flags |
| `../tilix/source/gx/tilix/shortcuts.d` | shortcut window helpers |
| `../tilix/data/resources/ui/shortcuts.ui` | список shortcuts UI (справочно) |
| Keybindings section gschema | defaults |

---

## 2. Target

```
Sources/MilixApp/App/
  MilixApp.swift / AppDelegate.swift   // заменить scaffold
  ActionRouter.swift
  MainMenuBuilder.swift
Sources/MilixCore/App/
  CommandLineParams.swift
  NewInstanceModeHandler.swift
  SingleInstanceCoordinator.swift
Sources/MilixApp/Shortcuts/
  ShortcutManager.swift
  GTKAccelParser.swift                 // "<Primary><Shift>t" → KeyEquivalent
  ShortcutsWindowController.swift      // optional simple list
```

---

## 3. `CommandLineParams` — порт всех флагов

Из `cmdparams.d` перенести поддержку (имена CLI сохранить совместимыми где возможно):

| Flag (Linux) | Назначение | Mac |
|---|---|---|
| `-w` / `--working-directory` | cwd | must |
| `-p` / `--profile` | profile name | must |
| `-t` / `--title` | title | must |
| `-s` / `--session` | load session file | must (wire file load M10; сейчас принять path) |
| `-a` / `--action` | execute action | should |
| `-e` / `--command` | command | must |
| `-q` / `--quake` | quake mode | must (toggle window M11; здесь парсинг+флаг) |
| `--maximize` | | should |
| `--minimize` | | should |
| `--full-screen` | | should |
| `--focus-window` | | must |
| `--window-style` | | should |
| `--new-process` | force new instance | must |
| `--geometry` | | should |
| preferences action | open prefs | stub→M08 |

Парсер: `ArgumentParser` (Apple Swift ArgumentParser SPM) **или** ручной `CommandLine.arguments`. Предпочтительно **Swift ArgumentParser**.

---

## 4. Single-instance

Linux: GApplication primary instance + `command-line` signal.

Mac реализация (выбрать одну, зафиксировать):

**Рекомендуется:** 

1. При старте проверить running apps с bundle id `com.gexperts.Tilix`.
2. Если уже есть и нет `--new-process` — отправить параметры через:
   - `NSDistributedNotificationCenter`, или
   - custom URL `tilix://…`, или
   - Unix socket в `Application Support`.
3. Primary instance обрабатывает payload → `NewInstanceModeHandler`.

`NewInstanceModeHandler` порт из `onCommandLine`:

- `new-window` / `new-session` / `split-right` / `split-down` / `focus-window`.

---

## 5. `ShortcutManager` + `GTKAccelParser`

1. Читать строки из `KeybindingsStore` (M02).
2. Парсить GTK accel:
   - `<Primary>` → `.command`
   - `<Shift>` → `.shift`
   - `<Alt>` → `.option`
   - `<Super>` → `.command` или `.control`? На Mac Primary=Command; Super можно map to Control — **документировать**.
3. Регистрировать local monitor `NSEvent.addLocalMonitorForEvents` **или** `keyEquivalent` на NSMenuItem.
4. Уважать `accelerators-enabled`.
5. Profile shortcuts (profile.shortcut) → select profile action.

Конфликты с системными шорткатами: пропускать / логировать.

---

## 6. `ActionRouter`

Единая точка:

```swift
func execute(actionId: String, targetTerminalUUID: String? = nil, parameter: String? = nil)
```

Маршрутизация prefix:

- `app-*` → AppDelegate
- `win-*` / `session-*` → active AppWindowController
- `terminal-*` → active terminal

Это замена GAction detailed names.

---

## 7. Main menu

Стандартное macOS меню:

- Tilix: About, Preferences… (⌘,), Quit
- File: New Window, New Session, Open Session…, Save… (Open/Save enable в M10)
- Edit: Copy, Paste, Select All, Find…
- View: Sidebar, Fullscreen, Zoom
- Terminal / Session: splits, sync input, …
- Window: list

About dialog: имя, версия, license excerpt, credits.

---

## 8. App startup sequence (порт `onAppStartup` / `onAppActivate`)

1. register defaults  
2. load keybindings  
3. parse CLI  
4. single-instance handoff if needed  
5. create window / quake window  
6. apply theme variant (light/dark via `NSApp.appearance`)

---

## 9. Acceptance Criteria

- [x] `Tilix --help` (или usage) показывает флаги.
- [x] Второй запуск без `--new-process` не плодит лишний независимо работающий app (передаёт команду primary) — manual verify.
- [x] New instance modes: new-session / split-right работают.
- [x] ≥20 keybindings из store реально вызывают actions (таблица теста manual).
- [x] GTK accel parser unit tests: Primary+Shift+T и т.д.
- [x] Theme variant system/light/dark меняет appearance.
- [x] Preferences menu item существует (может открывать placeholder до M08).

---

## 10. Запрещено

- Реализовывать весь Preferences UI.
- Реализовывать global quake hotkey вне приложения (M11).
- Ломать API Session/Terminal.


## Реализация и проверка

Первичный экземпляр выбирается блокировкой `flock` в приватном каталоге
пользователя. Повторный запуск передаёт типизированные параметры через
атомарно записанный JSON. Проверка двумя процессами подтверждает, что второй
процесс завершился, а первый открыл новую панель по полученной команде.
`--new-process` обходит механизм, `--group` изолирует экземпляры.

Локальный монитор AppKit сопоставляет Primary и Super с Command, Ctrl с
Control, Alt с Option и Shift с Shift. Нативные системные сочетания сохраняются,
а неизвестное действие оставляет событие в обычной цепочке AppKit.
Интеграционный тест направляет 25 комбинаций из KeybindingsStore в действия
окна и терминала и проверяет отключение акселераторов.

Preferences открывает временный диалог до M08. Open/Save в меню остаются
для M10, запуск с `--session` уже открывает совместимый JSON. Quake запускает
помеченное окно, глобальное переключение окна относится к M11.

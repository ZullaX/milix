# M06 — AppWindow, sessions list (tabs + sidebar)

**Статус:** Реализовано, на проверке интерфейса
**Зависимости:** M05  
**Цель:** порт `appwindow.d` + `sidebar.d` — окно с несколькими сессиями, вкладки и/или sidebar, new session, switch, reorder, fullscreen, header/toolbar actions (split buttons). Quake-специфика — только флаги/хуки, полная реализация M11.

---

## 1. Прочитать

| Путь | Фокус |
|---|---|
| `../tilix/source/gx/tilix/appwindow.d` | `AppWindow` actions, notebook, headerbar, session lifecycle |
| `../tilix/source/gx/tilix/sidebar.d` | populate sessions, notifications badges |
| `../tilix/source/gx/tilix/closedialog.d` | prompt on close |
| `../tilix/source/gx/tilix/customtitle.d` | window title editing |

---

## 2. Target

```
Sources/MilixApp/Window/
  AppWindowController.swift
  SessionTabBarView.swift
  SidebarViewController.swift
  ClosePrompt.swift
  WindowTitleController.swift
```

---

## 3. `AppWindowController`

Аналог `class AppWindow`:

```swift
final class AppWindowController: NSWindowController {
    private var sessions: [SessionController] = []
    private var activeSessionIndex: Int
    var isQuake: Bool                    // set by app; behavior M11
    // UI: toolbar / tab bar / sidebar / content host
}
```

### Must API

- `createSession(profileID:workingDirectory:)`
- `closeSession(uuid:)`
- `activateSession(uuid:)`
- `activateSession(index:)`
- `nextSession()` / `previousSession()`
- `reorderSession(from:to:)`
- `activeTerminalUUID` / `activeSession`
- `toggleSidebar()`
- `toggleFullscreen()`
- wire session actions: add-right/down/auto, sync-input toggle (state), close, name

### UI layout

```
NSWindow
└── content
    ├── NSTitlebarAccessory / custom toolbar:
    │   new session | sidebar toggle | add H | add V | find (stub) | hamburger menu
    ├── body: NSSplitView or manual
    │   ├── Sidebar (optional, position from settings sidebar-on-right)
    │   └── Main
    │       ├── TabBar if use-tabs
    │       └── active SessionLayoutView
```

Уважать `SETTINGS_USE_TABS_KEY` и `SETTINGS_TAB_POSITION_KEY` (top/bottom/left/right — left/right tabs = Should, top/bottom Must).

Если `use-tabs == false`: полагаться на sidebar для переключения (как Tilix).

---

## 4. Actions (window/session) must

| Action ID | |
|---|---|
| `session-add-right` | |
| `session-add-down` | |
| `session-add-auto` | |
| `session-close` | close session (with prompt) |
| `session-name` | rename dialog |
| `session-synchronize-input` | toggle |
| `win-view-sidebar` | toggle |
| `win-switch-to-session-0…9` | |
| `win-switch-to-next/previous-session` | |
| `win-reorder-previous/next-session` | |
| `win-fullscreen` | |
| `session-switch-to-terminal-0…9` | |
| `session-switch-to-terminal-up/down/left/right` | |
| `session-switch-to-next/previous-terminal` | |
| `session-resize-terminal-*` | |

Привязка клавиш — M07; здесь методы `@objc` / handler map `ActionRouter`.

---

## 5. Sidebar

Порт идей `sidebar.d`:

- список сессий: имя, thumbnail **optional** (можно цветной placeholder);
- индикатор «new output» / notification;
- click → activate;
- middle-click close если setting.

Screenshot thumbnails Tilix делает сложно — в M06: список + badge достаточно; thumbnail = Should.

---

## 6. Close prompts

Порт `closedialog.d` / settings:

- `prompt-on-close`
- `prompt-on-close-process` (если terminal busy / child not shell only — best-effort)
- `prompt-on-new-session` (optional dialog for profile pick — basic)

`NSAlert` достаточно.

---

## 7. Window title

Шаблон `app-title` из settings + variables (active session name / directory).  
Редактирование title — порт customtitle (double-click) = Should.

Сохранение frame: `window-save-state` / `window-state`.

---

## 8. Шаги

1. AppWindowController hosting one session (migrate from M05 demo).  
2. Multiple sessions + tab bar.  
3. Sidebar + setting position.  
4. Action handlers table.  
5. Close prompts.  
6. Fullscreen + window state restore.  
7. Manual smoke checklist → `_STATUS.md`.

---

## 9. Acceptance Criteria

- [x] ≥2 сессии в одном окне, переключение tabs и/или sidebar.
- [x] New session / close session с prompt.
- [x] Split buttons в toolbar работают на активной сессии.
- [x] Sync-input toggle меняет флаг сессии.
- [x] Fullscreen toggle.
- [x] `use-tabs` false → tabs скрыты, sidebar работает.
- [x] Linux `../tilix` не изменён.

---

## 10. Запрещено

- Global hotkey quake implementation (только `isQuake` property).
- Preferences window.
- Session file open/save UI (можно disabled menu items).


Автоматическая проверка AppKit охватывает переключение вкладок и боковой панели,
панели инструментов, reorder, prompt при закрытии окна и занятой сессии, оба
перехода fullscreen и восстановление рамки. Проверка интерфейса пользователем
предшествует переходу к M07. Find остаётся в M09, quake — в M11.

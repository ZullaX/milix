# M04 — TerminalViewController (порт ядра `terminal.d`)

**Статус:** Done

**Зависимости:** M02, M03  
**Цель:** перенести **логику класса Terminal** из `terminal.d` (~4.6k LOC) в Swift: профиль, title/badge templates, actions (copy/paste/zoom/reset/read-only/close), bell, dim inactive, transparency, scrollbar, encoding menu hooks, focus-follow-mouse hook, exit-action. Без полного DnD/sync (M10) и без search/bookmarks UI (M09) — но с API-заглушками.

---

## 0. Как работать со слабой моделью на огромном файле

`terminal.d` нельзя портировать «за один проход наизусть». Процесс:

1. Создать skeleton `TerminalViewController` с UUID, engine, profileID.
2. Портировать **секциями** по чеклисту ниже — каждая секция = PR-размерный коммит логики.
3. После каждой секции — manual smoke.
4. В конце — mapping audit файл.

Запрещено копировать D-код без понимания GTK-вызовов: каждый GTK widget заменяется AppKit аналогом.

---

## 1. Прочитать (частями)

| Секции `terminal.d` | Что искать |
|---|---|
| class fields / enums `DragQuadrant`, `SyncInputEventType` | состояние |
| `createUI` | иерархия виджетов |
| `createActions` | все terminal actions |
| `updateTitle` / `replaceVariables` / `updateBadge` | шаблоны |
| `paste` / `isPasteUnsafe` / `advancedPaste` | частично — полная advanced в M09 |
| `checkAutomaticProfileSwitch` | stub call в ProfileStore |
| profile apply / settings listeners | applyProfile |
| spawn / exit handlers | exit-action |
| zoom, read-only, reset | actions |
| `serialize` / `deserialize` terminal JSON | поля терминала в session file |

Также: `terminal/actions.d`, `terminal/util.d`, `customtitle.d` (логика title bar).

---

## 2. Target

```
Sources/MilixApp/Terminal/
  TerminalViewController.swift      // главный порт
  TerminalChromeView.swift          // title bar + container
  TerminalActionHandler.swift       // или методы внутри VC
Sources/MilixCore/Terminal/
  TerminalModels.swift              // DragQuadrant, SyncInputEvent, TerminalState
  TerminalSerialization.swift       // encode/decode terminal node fields
```

---

## 3. Модель состояния (must)

```swift
final class TerminalViewController: NSViewController {
    let uuid: String
    private(set) var profileID: String
    var overrideTitle: String?
    var overrideCommand: String?
    var overrideBadge: String?
    var synchronizeInput: Bool
    var synchronizeInputOverride: Bool
    var terminalID: Int                 // номер в сессии
    var isReadOnly: Bool
    private var engine: TerminalEngineProtocol
    // …
}
```

UUID генерировать при создании; можно передать существующий при deserialize.

---

## 4. UI chrome (AppKit)

Иерархия вместо GTK Overlay/Box:

```
NSView (root)
├── TerminalTitleBarView (опционально скрывается настройкой)
│   ├── title label (editable on demand — customtitle)
│   ├── bell icon
│   ├── menu button (profile/actions)
│   └── close button (если middle-click-close / button)
└── engine.view (fills rest)
```

Стили title: `normal` / `small` / `none` из `SETTINGS_TERMINAL_TITLE_STYLE_KEY`.  
`terminal-title-show-when-single` — скрывать title если один терминал в сессии (`isSingleTerminal` флаг, выставляет Session в M05).

---

## 5. Применение профиля (`applyProfile`)

При смене профиля / изменении settings:

- font (system monospace vs custom);
- fg/bg/palette / use-theme-colors;
- transparency percent → alpha фона (window/view);
- cursor shape/blink;
- scrollback lines / unlimited;
- scroll on output / keystroke;
- bell mode;
- bold-is-bright / allow-bold;
- cell width/height scale если engine поддерживает; иначе TODO(parity);
- custom command / login shell — только при **новом** spawn;
- encoding — best-effort (Mac обычно UTF-8; меню encodings в Should).

Слушать `ProfileStore` + `AppSettings` notifications.

---

## 6. Spawn / Exit

Порт логики:

- working directory: параметр конструктора / override;
- command: profile.customCommand если useCustomCommand, иначе login shell;
- env: TERM, COLORTERM; если `set-proxy-env` — прокинуть proxy (macOS system proxy optional);
- onExit → `ExitAction`: close / restart / hold (показать banner «process exited»).

---

## 7. Actions — полный список must для M04

Реализовать обработчики (меню можно временно через responder chain):

| Action ID | Поведение |
|---|---|
| `terminal-copy` | copy selection |
| `terminal-paste` | paste (+ unsafe check basic) |
| `terminal-select-all` | select all |
| `terminal-unselect-all` | clear selection if API allows |
| `terminal-zoom-in/out/normal` | change font size override |
| `terminal-reset` | reset terminal (DEC reset best-effort) |
| `terminal-reset-and-clear` | reset + clear scrollback |
| `terminal-read-only` | toggle feed ignore |
| `terminal-close` | notify delegate requestClose |
| `terminal-maximize` | notify delegate (Session handles) |
| `terminal-title-style` | cycle/change title style if applicable |
| `terminal-copy-as-html` | TODO(parity) stub OK в M04 если сложно |
| `terminal-paste-primary` | на Mac = paste (нет primary selection) — документировать |
| `terminal-scroll-up/down` | scroll |
| `terminal-page-up/down` | page scroll |
| `terminal-toggle-margin` | draw-margin if supported |

Отложить на M09 (заглушка `NSBeep` + TODO): find*, bookmark*, password*, advanced-paste*, file-browser, next/prev prompt, monitor-silence, sync-input-override (override flag можно уже хранить).

Delegate:

```swift
protocol TerminalDelegate: AnyObject {
    func terminalRequestClose(_ terminal: TerminalViewController)
    func terminalRequestMaximize(_ terminal: TerminalViewController)
    func terminalDidChangeTitle(_ terminal: TerminalViewController)
    func terminalNotifyProcessComplete(_ terminal: TerminalViewController, summary: String, body: String)
    func terminalSyncInput(_ terminal: TerminalViewController, text: String) // wire M10
}
```

---

## 8. Titles / variables

Порт `replaceVariables` + `updateTitle` + `updateDisplayText`:

Подставлять как минимум: title, iconTitle, directory, hostname, username, terminalID, columns, rows, appName.  
Источник directory/hostname — engine callbacks / `ProcessInfo` / stub.

Использовать `TitleFormatter` из M02.

---

## 9. Unsafe paste (базовый)

Порт `isPasteUnsafe`: если текст содержит `\n` и есть shell prompt heuristics / просто multi-line — показать `NSAlert` при `unsafe-paste-alert`.  
Полный advanced paste dialog — M09.

---

## 10. Dim inactive / focus

- При потере focus: применить `dim-transparency-percent` к фону/оверлею.
- `focus-follow-mouse`: mouseEntered → makeFirstResponder (настройка).

---

## 11. Serialization fields

Из `terminal.serialize` / deserialize — реализовать Codable поля терминала, которые пишет Tilix в session JSON (profile UUID, uuid, directory, title overrides, и т.д.). Точный список — выписать из `serialize` метода `terminal.d` в `M04_TERMINAL_JSON.md`.

Session tree wrapping — M05/M10; здесь только encode/decode **листа**.

---

## 12. Порядок секций (чеклист исполнителя)

- [x] A. Skeleton + chrome + embed engine
- [x] B. applyProfile + settings observers
- [x] C. spawn + exit-action
- [x] D. title/badge templates
- [x] E. actions copy/paste/zoom/reset/read-only/close
- [x] F. bell + dim + transparency
- [x] G. unsafe paste basic
- [x] H. terminal leaf serialization
- [x] I. Mapping audit `milestones/M04_MAPPING.md`

Каждая секция: прочитать соответствующий кусок D → написать Swift → smoke.

---

## 13. Acceptance Criteria

- [x] Одиночный TerminalViewController в окне: живой shell, title обновляется.
- [x] Смена профиля программно меняет цвета/шрифт.
- [x] Zoom in/out/normal работает.
- [x] Close action вызывает delegate.
- [x] ExitAction restart/hold/close работает для тестового `exit` в shell (hold/restart).
- [x] Transparency уважает settings (если enable-transparency).
- [x] `M04_MAPPING.md` содержит таблицу основных методов terminal.d → Swift (≥30 строк).
- [x] Нет реализации Session splits (это M05).

---


## 14. Запрещено

- Gtk код / VTE прямые вызовы.
- Полный Preferences UI.
- Quake.
- Drag-and-drop между панелями (M10).

---

## 15. Подсказка по объёму

Если не укладываешься: **Must** секции A–F и H; G и badge — Should. Но `M04_MAPPING.md` всё равно должен помечать непортированное как Pending→веха.

## Проверка и переносимые ограничения

- AppKit-тесты открывают терминал, обновляют заголовок через OSC, проверяют ввод, буфер обмена, resize,
  масштаб шрифта, смену профиля, прозрачность, read-only и закрытие окна.
- Отдельный тест проверяет close, restart, hold, ручной Relaunch и отмену запланированного restart в реальных PTY.
- Кодек проверен на JSON с ключами оригинала и на старом узле с отсутствующими опциональными полями.
- Аудит соответствия и отложенные детали перечислены в [M04_MAPPING.md](M04_MAPPING.md).
  Формат узла описан в [M04_TERMINAL_JSON.md](M04_TERMINAL_JSON.md).

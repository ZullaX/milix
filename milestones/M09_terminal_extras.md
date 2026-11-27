# M09 — Search, Advanced Paste, Hyperlinks, Bookmarks, Passwords

**Статус:** Реализовано, на проверке интерфейса
**Зависимости:** M04, M08  
**Цель:** добить «терминальные экстра» из Linux модулей: search UI, advanced paste, regex hyperlinks, bookmarks CRUD+insert, password insert via Keychain.

---

## 1. Прочитать

| Путь | Порт в |
|---|---|
| `../tilix/source/gx/tilix/terminal/search.d` | `SearchController.swift` |
| `../tilix/source/gx/tilix/terminal/advpaste.d` | `AdvancedPaste.swift` |
| `../tilix/source/gx/tilix/terminal/regex.d` | `HyperlinkMatcher.swift` |
| `../tilix/source/gx/tilix/terminal/password.d` | `PasswordManager.swift` |
| `../tilix/source/gx/tilix/bookmark/manager.d` | `BookmarkManager.swift` |
| `../tilix/source/gx/tilix/bookmark/bmeditor.d` + `bmchooser.d` + `bmtreeview.d` | UI chooser/editor |
| `../tilix/source/secret/*.d` | только семантика API — на Mac Keychain |

---

## 2. Target

```
Sources/MilixApp/Terminal/
  SearchBarView.swift
  AdvancedPasteViewController.swift
  HyperlinkCoordinator.swift
Sources/MilixCore/Terminal/
  TerminalSearchQuery.swift          // if not already
  HyperlinkMatcher.swift
  AdvancedPasteTransformer.swift
Sources/MilixCore/Bookmarks/
  Bookmark.swift
  BookmarkManager.swift
Sources/MilixApp/Bookmarks/
  BookmarkChooser.swift
  BookmarkEditor.swift
Sources/MilixCore/Security/
  PasswordStore.swift                // Keychain
Sources/MilixApp/Terminal/
  PasswordPicker.swift
```

---

## 3. Search

Actions: `terminal-find`, `terminal-find-next`, `terminal-find-previous`.

UI: overlay search bar (как Tilix) с опциями из settings defaults:

- match case, entire word, regex, wrap around;
- `always-use-regex-in-search`.

Движок: реализовать `findNext/Previous` в `SwiftTermEngine` (M03 stubs). Если buffer API ограничен — document limitation и сделай best-effort search по видимому/scrollback buffer.

---

## 4. Advanced paste

Порт опций:

- replace tabs → N spaces (`advanced-paste-space-count`);
- replace CRLF;
- strip first comment char / trailing whitespace (global settings);
- dialog показывает editable preview перед вставкой;
- `paste-advanced-default` → обычный paste открывает advanced.

Unsafe paste alert уже в M04 — интегрировать.

Primary paste на Mac: эквивалент обычного paste + лог.

---

## 5. Hyperlinks

Порт `regex.d`:

- встроенные матчеры URL/file;
- custom hyperlinks из profile + global settings (`custom-hyperlinks` format как в Tilix — обычно `regex;command` / изучить формат в D коде и gschema description);
- click / Cmd-click открывает URL (`NSWorkspace.shared.open`);
- cursor change over link = Should.

Составить `M09_HYPERLINK_FORMAT.md` с точным форматом строк.

---

## 6. Bookmarks

Порт manager:

- дерево folder/bookmark;
- поля: name, command, path, protocol-ish types как в D;
- persist JSON в `Paths.bookmarksFile`;
- actions: `terminal-select-bookmark`, `terminal-add-bookmark`;
- insert: `feed(bookmark.terminalCommand)` + optional Return (`bookmark-include-return`).

UI: panel/popover chooser + editor window.

---

## 7. Passwords (Keychain)

Порт UX `password.d` без libsecret:

```swift
final class PasswordStore {
    func save(account: String, password: String, service: String = "Tilix") throws
    func load(account: String) throws -> String?
    func delete(account: String) throws
    func listAccounts() throws -> [String]
}
```

Action `terminal-insert-password`: picker → feed password (+ Return if setting).  
Никогда не логировать секрет в trace.

---

## 8. Прочие actions добить

| Action | |
|---|---|
| `terminal-insert-number` | insert terminalID |
| `terminal-layout` | dialog layout options if exists in terminal/layout.d |
| `terminal-save` | save terminal scrollback to file |
| `terminal-monitor-silence` | toggle flag (notify M11) |
| `terminal-next/previous-prompt` | best-effort / TODO if no prompt marks |

Read `terminal/layout.d` and port if small.

---

## 9. Acceptance Criteria

- [ ] Find next/prev работает на тестовом выводе.
- [ ] Advanced paste трансформы покрыты unit tests + dialog вставляет.
- [ ] URL click открывает браузер.
- [ ] Custom hyperlink format задокументирован и парсится.
- [ ] Bookmarks persist restart.
- [ ] Password save/load через Keychain; insert в PTY.
- [ ] Все связанные actions подключены к ActionRouter/ShortcutManager.

---

## 10. Запрещено

- Хранить пароли в UserDefaults/JSON plaintext.
- Ломать sync/DnD (ещё не сделаны — не оставлять регрессий compile).


## Реализация и проверка

Автоматические проверки на встроенном дисплее покрывают интерфейс поиска,
поиск по выводу PTY без циклического перехода, вставку из диалога, формат
закладок и передачу временной записи Keychain в PTY без буфера обмена.
Открытие ссылки внешним приложением оставлено для ручной проверки.
Формат пользовательских правил описан в [M09_HYPERLINK_FORMAT.md](M09_HYPERLINK_FORMAT.md).

Переход по приглашениям использует метки OSC 133, если оболочка их выводит.
Действие Monitor Silence переключает состояние панели, уведомления относятся
к M11. HTML содержит экранированный текст без цветов.

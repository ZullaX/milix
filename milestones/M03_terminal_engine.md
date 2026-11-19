# M03 — TerminalEngine (SwiftTerm как замена VTE)

**Статус:** Pending  
**Зависимости:** M01 Done (M02 желателен, но не блокирует)  
**Цель:** ввести протокол `TerminalEngineProtocol` и реализацию на SwiftTerm, которая закрывает **весь** набор VTE-операций, используемых Tilix. UI tiling ещё нет — демо: одно окно с одним живым shell.

---

## 0. Контекст

В Linux VTE — виджет. В Tilix к нему обращаются из `terminal.d`, `exvte.d`, `gx/gtk/vte.d`.

На Mac **запрещено** тащить VTE. Используем:

- SPM dependency: `https://github.com/migueldeicaza/SwiftTerm` (актуальный major на момент работы).

Все фичи выше движка (профили, сплиты) будут говорить **только** с протоколом, не с SwiftTerm напрямую.

---

## 1. Прочитать

| Путь | Фокус |
|---|---|
| `../tilix/source/gx/gtk/vte.d` | feature detection helpers |
| `../tilix/source/gx/tilix/terminal/exvte.d` | extended VTE API usage |
| `../tilix/source/gx/tilix/terminal/terminal.d` | все вызовы `vte.` / `terminal.` (составить inventory) |
| SwiftTerm README / `LocalProcessTerminalView` docs | API |

### Шаг 1a — Inventory VTE calls

Перед кодом выполнить и сохранить результат в `milestones/M03_VTE_INVENTORY.md`:

```bash
rg -n '\bvte\.|VteTerminal|TerminalFeature|spawnAsync|feedChild|getText|searchFind|setColors|setFont' \
  ../tilix/source/gx/tilix/terminal/ ../tilix/source/gx/gtk/vte.d ../tilix/source/gx/tilix/terminal/exvte.d
```

Сгруппировать по категориям: spawn, I/O, colors/font, scrollback, search, selection/clipboard, hyperlink, bell, size, misc.

---

## 2. Target

```
Sources/MilixCore/Terminal/
  TerminalEngineProtocol.swift
  TerminalFeatures.swift
  TerminalColorPalette.swift
Sources/MilixApp/Terminal/
  SwiftTermEngine.swift          // NSView-backed
  TerminalDemoHost.swift         // optional, or wire in AppDelegate
Package.swift                    // add SwiftTerm dependency
```

---

## 3. `TerminalFeatures`

Порт enum feature flags из `gx/gtk/vte.d` / checks:

```swift
struct TerminalFeatures: OptionSet {
    // map from Linux TerminalFeature where applicable
    static let eventNotification
    static let digraphs
    // …
}
```

На Mac: возвращать реалистичный набор того, что умеет SwiftTerm + то, что реализуем сами выше (notify, triggers). Несовместимые VTE patches (Fedora notify patches) → feature false + позже эмуляция в M11.

---

## 4. `TerminalEngineProtocol`

Минимальный контракт (расширяй по inventory, но **все** пункты ниже must):

```swift
protocol TerminalEngineProtocol: AnyObject {
    var view: NSView { get }                 // для встраивания
    var uuid: String { get }

    // Lifecycle
    func spawn(command: [String], workingDirectory: String?, environment: [String: String]) throws
    func terminate()

    // I/O
    func feed(_ text: String)                // ≈ feedChild
    func feed(_ data: Data)

    // Appearance
    func applyPalette(_ palette: TerminalColorPalette)
    func setFont(_ font: NSFont)
    func setCursorShape(_ shape: CursorShape)
    func setCursorBlink(_ blink: CursorBlinkMode)

    // Scroll / size
    func setScrollbackLines(_ lines: Int)    // or unlimited
    func scrollToBottom()
    var columns: Int { get }
    var rows: Int { get }

    // Selection / clipboard helpers
    func copySelectionToPasteboard()
    func pasteFromPasteboard()
    func selectAll()
    var hasSelection: Bool { get }
    func getSelectedText() -> String?

    // Search (can stub returning false until M09, but API must exist)
    func findNext(_ query: TerminalSearchQuery) -> Bool
    func findPrevious(_ query: TerminalSearchQuery) -> Bool

    // State
    var windowTitle: String? { get }
    var currentDirectory: String? { get }    // OSC 7 if available; else nil
    var isBusy: Bool { get }                 // best-effort

    // Events (callbacks)
    var onTitleChange: ((String) -> Void)? { get set }
    var onDirectoryChange: ((String) -> Void)? { get set }
    var onBell: (() -> Void)? { get set }
    var onExit: ((Int32) -> Void)? { get set }
    var onCommit: ((String) -> Void)? { get set }  // for sync input M10
    var onSelectionChanged: (() -> Void)? { get set }
}
```

`TerminalColorPalette`: fg, bg, cursor, bold, 16 colors, optional highlight.

`TerminalSearchQuery`: text, matchCase, wholeWord, regex, wrap.

---

## 5. `SwiftTermEngine`

Реализация:

1. Обернуть `LocalProcessTerminalView` (или актуальный класс SwiftTerm).
2. `view` возвращает этот NSView.
3. `spawn`: login shell по умолчанию — `/bin/zsh -l` или `UserDefaults` shell; env: `TERM=xterm-256color`, `COLORTERM=truecolor`, `LANG` из окружения, `TILIX_ID`/`VTE_VERSION` аналоги по желанию.
4. Цвета: API SwiftTerm для ANSI palette / foreground / background.
5. Font: monospace.
6. Title: подписаться на title updates SwiftTerm.
7. Exit: callback когда child умер.
8. `feed`: отправка байтов в PTY (для sync input / password insert).

Если какой-то метод VTE **нельзя** сделать в SwiftTerm сразу:

```swift
// TODO(parity): VTE searchFindNext — implement in M09 using buffer scrape
```

Но для M03 must работать: spawn, feed, colors, font, copy/paste/selectAll, title callback, exit callback, resize вместе с view.

---

## 6. Интеграция в App

Заменить M01 placeholder:

- Окно содержит `SwiftTermEngine.view` fill constrains.
- Spawn default shell при launch.
- Cmd+Q работает.

Это **временный** host; в M04/M06 его заменит `TerminalViewController` / `AppWindowController`.

---

## 7. Package.swift

Добавить dependency SwiftTerm. Закрепить revision/version в `Package.resolved` (закоммитить).

---

## 8. Тесты

Unit-тесты UI/PTY ограничены. Сделать:

1. `TerminalColorPalette` hex parse tests (`#RRGGBB` → components).
2. Protocol smoke: mock engine для будущих Session tests.
3. Manual checklist в `_STATUS.md`:
   - shell стартует;
   - `ls` / цвета работают;
   - copy/paste;
   - resize окна меняет cols/rows;
   - закрытие окна не крашит.

---

## 9. Acceptance Criteria

- [ ] `M03_VTE_INVENTORY.md` создан и покрывает основные вызовы.
- [ ] `TerminalEngineProtocol` объявлен в Core.
- [ ] `SwiftTermEngine` запускает интерактивный shell в окне.
- [ ] applyPalette / setFont видны глазами (manual).
- [ ] feed("echo hi\n") печатает в терминале (можно временной кнопкой Debug или тестом manual).
- [ ] Нет прямых импортов SwiftTerm **вне** `SwiftTermEngine.swift` (и fileprivate helpers).
- [ ] `swift build` OK.

---

## 10. Запрещено

- Писать tiling / Session.
- Портировать весь `terminal.d` (это M04).
- Использовать `Process` без PTY «псевдотерминала» вместо SwiftTerm.

---

## 11. Риски и решения

| Риск | Решение |
|---|---|
| SwiftTerm API отличается от ожиданий | Адаптер в одном файле; протокол стабилен |
| Нет getTextRange как в VTE | В M09/M11 — читать buffer API SwiftTerm или approximate |
| OSC 7 cwd | Парсить если SwiftTerm отдаёт; иначе `pwd` heuristics позже |
| Login shell на Mac | `zsh -l`; профиль custom-command — M04 |

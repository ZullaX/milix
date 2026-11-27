# M03b — Core-типы терминального слоя (Tilix на macOS)

**STATUS:** DONE
**ROLE:** worker-implement
**FILES:**
- Sources/MilixCore/Terminal/TerminalEngineProtocol.swift (создан)
- Sources/MilixCore/Terminal/TerminalSearchQuery.swift (создан)
- Sources/MilixCore/Terminal/TerminalFeatures.swift (исправлена видимость)
- Sources/MilixCore/Terminal/TerminalColorPalette.swift (без правок, сверен)
- Tests/MilixTests/TerminalFeaturesTests.swift (создан)
- Tests/MilixTests/TerminalEngineProtocolTests.swift (создан, mock)
- Tests/MilixTests/TerminalColorPaletteTests.swift (без правок, сверен)

**DONE:**
1. **TerminalFeatures.swift** — добавлен `public` ко всем 27 feature flags (`static let` → `public static let`), к `allDefined` и `unsupportedFeatures`. `supportedFeatures` уже был `public static var`. Все члены теперь в публичном API.
2. **TerminalEngineProtocol.swift** — создан полный протокол (32 требования) согласно spec M03 §4:
   - Встраивание: `view: NSView`, `uuid: String`
   - Жизненный цикл: `spawn(command:workingDirectory:environment:) throws`, `terminate()`
   - I/O: `feed(_ text: String)`, `feed(_ data: Data)`
   - Размеры: `setSize(columns:rows:)`, `columns: Int`, `rows: Int`
   - Состояние: `isRunning`, `windowTitle`, `currentDirectory`, `isBusy`
   - Внешность: `applyPalette(_:)`, `setFont(_:)`, `setCursorShape(_:)`, `setCursorBlink(_:)`, `setScrollbackLines(_:)`
   - Скролл: `scrollToBottom()`
   - Выделение/буфер обмена: `copySelectionToPasteboard()`, `pasteFromPasteboard()`, `selectAll()`, `hasSelection`, `getSelectedText()`
   - Поиск: `findNext(_:)`, `findPrevious(_:)` (stub — false до M09)
   - Колбэки: `onTitleChange`, `onDirectoryChange`, `onBell`, `onExit`, `onCommit`, `onSelectionChanged` (все `get set`)
3. **TerminalSearchQuery.swift** — создан: `SearchDirection` (forward/backward), `SearchMatchMode` OptionSet (caseSensitive/wholeWord/regularExpression), `TerminalSearchQuery` (text, matchMode, direction, wrapAround) + convenience-фабрики. Все `public` + `Sendable`.
4. **TerminalFeaturesTests.swift** — 10 тестов: non-empty supported, disjoint unsupported/supported, allDefined-exact-count, specific flags (bracketedPaste/unicodeCaseFold/dynamicColorMode unsupported), description formatting.
5. **TerminalEngineProtocolTests.swift** — mock `MockTerminalEngine` с полной конформностью, 10 smoke-тестов: initialState, spawn/terminate lifecycle, feed, resize, callbacks, selection, appearance, search, SearchQuery convenience-инициализаторы.
6. **TerminalColorPalette.swift** — сверен со spec (fg/bg/cursor/bold/16 ANSI + highlight), все public, без правок.
7. **TerminalColorPaletteTests.swift** — 17 тестов hex-парсинга (#RRGGBB/#RRGGBBAA), сверен со spec §8.1.

**LEFT:** нет (M03b полностью закрыт). M03c — реализация `SwiftTermEngine` по контракту протокола.

**FACTS:**
- `CursorShape` и `CursorBlinkMode` — существующие типы из `Sources/MilixCore/Settings/SettingsKeys.swift` (`enum ... String, CaseIterable, Codable`). НЕ переопределены.
- Протокол импортирует `AppKit` (NSView, NSFont). Модели поиска — чистый Swift (Foundation).
- SwiftTerm (`migueldeicaza/SwiftTerm`) подключает M03c в Package.swift. M03b БЕЗ зависимости от SwiftTerm.
- `environment` в `spawn()` — ключи для SwiftTerm: `TERM="xterm-256color"`, `COLORTERM="truecolor"`, `LANG` из локали.
- Поиск `findNext/findPrevious` — stub (всегда false). Реализация в M09 через buffer scrape SwiftTerm.
- `onCommit` — для sync input M10, пока stub.
- `isBusy` — best-effort, без точного определения в M03b.
- Файлы продукта — только в `tilix_for_mac/Sources/MilixCore/Terminal/` и `tilix_for_mac/Tests/MilixTests/`.
- Package.swift НЕ троган (добавит M03c).

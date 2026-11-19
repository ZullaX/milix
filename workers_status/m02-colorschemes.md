# M02 — ColorSchemes (порт модели цветовых схем Tilix)

STATUS: DONE

ROLE: worker

FILES:
- tilix_for_mac/Sources/MilixCore/ColorSchemes/ColorScheme.swift
- tilix_for_mac/Sources/MilixCore/ColorSchemes/ColorSchemeStore.swift
- tilix_for_mac/Tests/MilixTests/ColorSchemeStoreTests.swift

DONE:
- Создан `ColorScheme` — `struct`, Codable, Equatable, Identifiable. Поля: `id: String` (computed из `name`), `name: String`, `comment: String?`, `useThemeColors: Bool`, `foregroundColor: String?`, `backgroundColor: String?`, `palette: [String]` (16 элементов).
- CodingKeys со snake_case ключами gschema JSON: `"name"`, `"comment"`, `"use-theme-colors"`, `"foreground-color"`, `"background-color"`, `"palette"`. Используется `rawValue` key decoding strategy (НЕ `.convertFromSnakeCase`), т.к. ключи содержат дефисы.
- Кастомный `init(from decoder)` — `foregroundColor` и `backgroundColor` декодируются как опциональные (`decodeIfPresent`), что корректно обрабатывает `linux.json` (нет этих полей). `useThemeColors` всегда присутствует (bool, default false).
- `palette` нормализуется до 16 элементов: если меньше — дополняется пустыми строками, если больше — усечётся. Метод `palette16() -> [String]` для явного запроса нормализованной палитры.
- `Equatable` сравнивает по `id` (т.е. по `name`) — соответствует семантике D-кода (dup-имя объединяется).
- Создан `ColorSchemeStore` — `enum` без инстанса, статические методы:
  - `loadBundled()` — читает `*.json` из `Paths.bundledSchemes` (Bundle.module.resourceURL/schemes), сортирует по имени.
  - `loadUser()` — читает `*.json` из `Paths.schemesDir` (Application Support/Tilix/schemes).
  - `allSchemes()` — bundled + user, user перекрывает bundled по имени (dedup by name).
  - `scheme(named:)` — поиск по имени из allSchemes().
  - `apply(_ scheme:values:)` — пишет в словарь: `use-theme-colors` (всегда), `foreground-color` (если есть), `background-color` (если есть), `palette` (16 элементов). При nil scheme — ничего не делает.
  - `decodeSafe(_ url:)` — приватный хелпер: ловит ошибки парсинга/декодирования, пишет `print` предупреждение, возвращает nil (не крашит).
- Создан `ColorSchemeStoreTests` с 10 тестами:
  - `testLoadBundledReturnsNineSchemes` — 9 схем.
  - `testBundledSchemesHaveCorrectNames` — все 9 имён (base16: Twilight (dark), Linux, Material, Monokai Dark, Orchis, Solarized Dark, Solarized Light, Tango, Yaru).
  - `testAllBundledSchemesHavePaletteCount16` — у каждой palette.count == 16.
  - `testLinuxSchemeDecodesWithoutForegroundBackground` — useThemeColors=true, foreground/background=nil.
  - `testSchemeNamedFindsExisting` / `testSchemeNamedReturnsNilForUnknown`.
  - `testApplyWritesColorsForRegularScheme` — foreground-color, background-color, palette, use-theme-colors для Solarized Dark.
  - `testApplyWritesOnlyThemeAndPaletteForLinuxScheme` — только use-theme-colors и palette, без foreground/background.
  - `testLoadUserRoundTrip` — temp PathConfiguration, запись JSON, loadUser находит, поля совпадают.
  - `testCorruptedJsonIsSkippedWithWarning` — битый JSON не крашит, empty результат.

LEFT:
- Нет.

FACTS:
- 9 bundled JSON-файлов в `tilix_for_mac/Sources/MilixCore/Resources/schemes/` — все используют snake_case ключи с дефисами (`use-theme-colors`, `foreground-color` и т.д.).
- `linux.json` — единственный.scheme без `foreground-color` и `background-color`, но с `use-theme-colors: true`.
- `orchis.json` — содержит дополнительные ключи (`use-highlight-color`, `highlight-foreground-color`, `cursor-foreground-color` и др.) — они игнорируются Decoder-ом (не в CodingKeys).
- `Paths.bundledSchemes` использует `Bundle.module.resourceURL` в SPM и `Bundle.main.resourceURL` в Xcode-таргете.
- `Paths.schemesDir` = `PathConfiguration.current.applicationSupport/schemes`.
- `PathConfiguration.current` — глобальная переменная, подменяется в тестах на temp-каталог (паттерн из ProfileStoreTests).
- Сортировка схем по имени соответствует D-коду: `sort!("a.name < b.name")(schemes)`.
- Dedup: user-схема с тем же именем что bundled — подавляет bundled (user приоритетнее).
- Package.swift уже настроен: ресурсы `.copy("Resources/schemes")` добавлены, таргет MilixTests зависит от MilixCore.

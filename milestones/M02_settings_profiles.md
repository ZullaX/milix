# M02 — Settings, Profiles, Color Schemes (домен без UI)

**Статус:** Pending  
**Зависимости:** M01 Done  
**Цель:** полностью перенести **модель** настроек, профилей и цветовых схем с GSettings на UserDefaults/JSON так, чтобы UI (M08) и Terminal (M04) только читали/писали эти API.

---

## 0. Контекст

В Linux почти все настройки живут в:

- `com.gexperts.Tilix.Settings` — глобальные;
- `com.gexperts.Tilix.Profile` + `ProfilesList` — профили по UUID;
- `com.gexperts.Tilix.Keybindings` — шорткаты;
- JSON files в `data/schemes` + user schemes в config dir.

На Mac UI Preferences ещё нет — только programmatic API + unit tests.

---

## 1. Прочитать обязательно

| Путь | Фокус |
|---|---|
| `../tilix/data/gsettings/com.gexperts.Tilix.gschema.xml` | **Все** ключи, типы, defaults, enums |
| `../tilix/source/gx/tilix/preferences.d` | `SETTINGS_*` константы, `ProfileManager` |
| `../tilix/source/gx/tilix/colorschemes.d` | загрузка схем |
| `../tilix/source/gx/tilix/constants.d` | title variables (VAR_*) |
| `../tilix/data/schemes/*.json` | формат схемы |

---

## 2. Target файлы

```
Sources/MilixCore/
  Settings/
    SettingsKeys.swift          // все raw keys + enum values
    AppSettings.swift           // global settings facade
    KeybindingsStore.swift      // action-id → shortcut string
    Profile.swift               // struct Profile + all fields
    ProfileStore.swift          // list/default CRUD (≈ ProfileManager)
  ColorSchemes/
    ColorScheme.swift
    ColorSchemeStore.swift
  Constants/
    Constants.swift             // дополнить VAR_* из constants.d
  Platform/
    Paths.swift                 // Application Support paths
Tests/MilixTests/
  SettingsRoundTripTests.swift
  ProfileStoreTests.swift
  ColorSchemeStoreTests.swift
```

---

## 3. `Paths.swift`

Реализовать:

```swift
enum Paths {
    static var applicationSupport: URL
    // ~/Library/Application Support/Tilix
    static var profilesDir: URL
    static var schemesDir: URL      // user-writable schemes
    static var bookmarksFile: URL   // for M09
    static var bundledSchemes: URL  // from Bundle.module
}
```

Создавать директории lazy при первом обращении (`FileManager.createDirectory`).

---

## 4. `SettingsKeys.swift`

Правила:

1. Пройти gschema и `preferences.d`.
2. Для **каждого** ключа Settings / Profile / Keybindings создать:

```swift
enum AppSettingKey: String, CaseIterable {
    case windowState = "window-state"
    case quakeHeightPercent = "quake-height-percent"
    // ...
}
```

3. Для enum-значений из gschema — отдельные Swift enums с `String` rawValue **точно как в XML**:

```swift
enum ThemeVariant: String, Codable, CaseIterable {
    case system, light, dark
}
enum NewInstanceMode: String, Codable, CaseIterable {
    case newWindow = "new-window"
    case newSession = "new-session"
    case splitRight = "split-right"
    case splitDown = "split-down"
    case focusWindow = "focus-window"
}
// CursorShape, BellMode, ExitAction, EraseBinding, QuakeAlignment, …
```

4. Составить таблицу в комментарии или `docs` не нужно — достаточно `CaseIterable` + тестов, что default values совпадают.

### Минимальный чеклист ключей Settings (все must)

Скопировать имена из gschema секции `com.gexperts.Tilix.Settings` (включая quake-*, search-*, paste-*, background-image-*, use-tabs, tab-position, process-monitor, custom-hyperlinks, triggers, …).

### Profile keys (все must)

Все ключи `com.gexperts.Tilix.Profile` из gschema: colors, palette, font, scrollback, bell, cursor, encoding, custom-command, login-shell, exit-action, automatic-switch, badge-*, notify-silence-*, custom-hyperlinks, triggers, draw-margin, cell scales, …

### Keybindings keys (все must)

Все `key name` из секции Keybindings (полный список в `PORT_PLAN` / gschema). Хранить как `[String: String]` map `actionId → accelerator`.

Формат accelerator в Linux GTK: `"<Primary><Shift>t"`.  
**На Mac:** хранить **исходную GTK-строку** в store (для совместимости/порта логики), а в M07 добавить конвертер GTK accel → `NSEvent` modifier+key. В M02 конвертер **не обязателен**, но API:

```swift
struct KeybindingsStore {
    func shortcut(for actionId: String) -> String
    func setShortcut(_ value: String, for actionId: String)
    func resetToDefaults()
}
```

Defaults — из default tags gschema.

---

## 5. `AppSettings.swift`

Фасад:

```swift
final class AppSettings {
    static let shared = AppSettings()
    // typed getters/setters
    var themeVariant: ThemeVariant { get set }
    var useTabs: Bool { get set }
    var quakeHeightPercent: Int { get set }
    // …
    func registerDefaults()
    var changePublisher: /* Notification name or callback */
}
```

Хранение:

- `UserDefaults(suiteName: Constants.applicationID)` или standard с префиксом `com.gexperts.Tilix.`.
- `register(defaults:)` из таблицы defaults gschema.
- Массивы (`as` в GVariant) → `[String]`.
- При изменении — `NotificationCenter.default.post(name: .tilixSettingsChanged, object: key)`.

**Не** использовать GSettings/dconf.

---

## 6. `Profile` + `ProfileStore`

### `Profile` struct

Все поля профиля как typed properties. `id: String` (UUID string).  
`palette: [String]` ровно 16 цветов `#RRGGBB`.

Defaults взять из gschema `<default>` профиля.

### `ProfileStore` (порт `ProfileManager` / `prfMgr`)

Методы-аналоги (имена Swift):

| Linux ProfileManager (искать в preferences.d) | Swift |
|---|---|
| list / getProfileUUIDs | `allProfileIDs() -> [String]` |
| getProfileSettings / get | `profile(id:) -> Profile` |
| createProfile | `createProfile(name:) -> Profile` |
| deleteProfile | `deleteProfile(id:)` |
| default profile uuid | `defaultProfileID` get/set |
| clone | `duplicateProfile(id:) -> Profile` |
| findProfileForState (triggers auto switch) | stub `findProfileID(username:hostname:directory:) -> String?` returning nil for now; full logic M12 |

Персистенция:

- `~/Library/Application Support/Tilix/profiles/<uuid>.json` (Codable);
- индекс `profiles/index.json`: `{ "list": ["uuid…"], "default": "uuid" }`.

При первом запуске: создать Default profile, если list пуст.

---

## 7. Color schemes

### Формат (уже есть)

```json
{
  "name": "Solarized Dark",
  "comment": "...",
  "use-theme-colors": false,
  "foreground-color": "#839496",
  "background-color": "#002B36",
  "palette": [ "#073642", … 16 items ]
}
```

### `ColorSchemeStore`

- `loadBundled()` из `Bundle.module` schemes;
- `loadUser()` из `Paths.schemesDir`;
- `allSchemes() -> [ColorScheme]`;
- `scheme(named:)`;
- `apply(_ scheme:to profile:inout Profile)` — выставляет fg/bg/palette/useThemeColors.

Порт логики из `colorschemes.d` (парсинг, игнор битых файлов с warning log).

---

## 8. Title / badge variables

Из `constants.d` перенести список переменных (`${title}`, `${directory}`, `${hostname}`, …) в:

```swift
enum TitleVariable: String, CaseIterable {
    case title = "title"
    // …
}
```

Функцию подстановки реализуй как чистую:

```swift
enum TitleFormatter {
    static func expand(_ template: String, values: [String: String]) -> String
}
```

Полная интеграция с VTE title — M04; здесь — unit tests на expand.

---

## 9. Шаги выполнения

1. Создать `Paths.swift` + тесты создания директорий (во temporary directory — инъекция base URL для тестов!).
2. Сгенерировать `SettingsKeys.swift` + enums из gschema (можно скриптом один раз, но результат — checked-in Swift).
3. `AppSettings` + round-trip tests для: Bool, Int, String, [String], enum.
4. `Profile`/`ProfileStore` + CRUD tests.
5. `ColorSchemeStore` + test «все bundled схемы парсятся, palette.count == 16».
6. `KeybindingsStore` + test «все action ids из gschema имеют default».
7. `TitleFormatter` tests.
8. Обновить `_STATUS.md`.

**Важно для тестов:** не писать в реальный Application Support. Добавь:

```swift
struct PathConfiguration {
    var applicationSupport: URL
    static var current: PathConfiguration
}
```

В тестах подменяй на `FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)`.

---

## 10. Acceptance Criteria

- [ ] Все ключи Settings/Profile/Keybindings из gschema представлены в Swift (проверить count: Keybindings ≈ 80+, Profile ≈ 50+, Settings ≈ 60+).
- [ ] Defaults совпадают с gschema для выборки из ≥15 ключей (тест).
- [ ] Profile CRUD работает на temp disk.
- [ ] 9 bundled schemes парсятся.
- [ ] `TitleFormatter.expand` покрыт тестами.
- [ ] Нет AppKit UI (кроме того что уже в App target).
- [ ] `swift test` зелёный.

---

## 11. Запрещено

- Preferences windows.
- Чтение GSettings через Homebrew glib.
- Подключение SwiftTerm.
- Реализация auto profile switch (только stub).

---

## 12. Definition of mapping completeness

В конце вехи создать файл `milestones/M02_KEY_AUDIT.md` со счётчиками:

```
Settings keys in gschema: N
Settings keys in Swift: N
Profile keys: …
Keybindings: …
Missing: (list or "none")
```

Без этого файла веха не Done.

# M01 — Каркас проекта, конвенции, assets

**Статус:** Pending  
**Зависимости:** нет  
**Цель:** создать собираемый Swift-пакет/приложение `Tilix` с пустой оболочкой AppKit, структурой каталогов из `PORT_PLAN.md`, скопированными схемами цветов и файлом статуса.

---

## 0. Контекст для исполнителя

Ты **не** портируешь логику терминала в этой вехе. Только инфраструктура, чтобы следующие вехи писали код в предсказуемые места.

Исходный Linux-проект: `../tilix/` (относительно `tilix_for_mac/`).

---

## 1. Входные артефакты (прочитать)

| Путь | Зачем |
|---|---|
| `../PORT_PLAN.md` | Архитектура, правила |
| `../tilix/LICENSE` | Скопировать |
| `../tilix/CREDITS.md` | Скопировать / адаптировать |
| `../tilix/source/gx/tilix/constants.d` | Bundle id, имя, версия |
| `../tilix/data/schemes/*.json` | Assets |
| `../tilix/data/resources/icons/**` | Иконки действий (SVG/PNG) |
| `../tilix/data/pkg/desktop/` | Метаданные имени приложения (справочно) |

---

## 2. Target — что создать

```
tilix_for_mac/
├── PORT_PLAN.md                    (уже есть — не перезаписывать)
├── milestones/…                    (уже есть)
├── milestones/_STATUS.md           ← создать
├── README.md                       ← создать (кратко: как собрать)
├── LICENSE                         ← копия MPL-2.0
├── CREDITS.md
├── Package.swift                   ← SPM + executable target
├── Sources/Tilix/
│   ├── App/
│   │   ├── main.swift
│   │   └── AppDelegate.swift
│   ├── Constants/
│   │   └── Constants.swift         ← минимальный порт constants.d (только ID/version/name)
│   └── Placeholder.swift           ← можно не делать, если есть App
├── Resources/
│   ├── schemes/                    ← копия всех json из tilix/data/schemes
│   └── Icons/                      ← копия symbolic icons (по возможности)
└── Tests/MilixTests/
    └── SmokeTests.swift
```

**Решение по сборке (зафиксировано):**

- Использовать **Swift Package Manager** с типом `.executable` + `@main`.
- Дополнительно позже (M12) можно добавить `.xcodeproj` через `swift package generate-xcodeproj` **или** ручной Xcode wrapper — в M01 достаточно SPM.
- Платформа: `.macOS(.v13)`.

Альтернатива, если SPM+AppKit lifecycle неудобен: создать `Tilix.xcodeproj` вручную (App target). Тогда структура `Sources/` та же. Выбери **один** путь и зафиксируй в `_STATUS.md`.

---

## 3. Шаги (выполнять по порядку)

### Шаг 1 — `_STATUS.md`

Создать `milestones/_STATUS.md`:

```markdown
# Port status

| Milestone | Status | Date | Notes |
|-----------|--------|------|-------|
| M01 | In Progress | YYYY-MM-DD | |
| M02 | Pending | | |
| M03 | Pending | | |
| M04 | Pending | | |
| M05 | Pending | | |
| M06 | Pending | | |
| M07 | Pending | | |
| M08 | Pending | | |
| M09 | Pending | | |
| M10 | Pending | | |
| M11 | Pending | | |
| M12 | Pending | | |
```

### Шаг 2 — LICENSE / CREDITS / README

- Скопировать `../tilix/LICENSE` → `LICENSE`.
- `CREDITS.md`: указать оригинал Gerald Nunn / Tilix contributors + SwiftTerm + пометку «macOS port».
- `README.md` (кратко):
  - что это порт Tilix на Swift;
  - как собрать: `swift build` / открыть в Xcode;
  - ссылка на `PORT_PLAN.md`;
  - исходник: соседняя папка `tilix/`.

### Шаг 3 — `Package.swift`

Требования:

```swift
// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Tilix",
    defaultLocalization: "en",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "Tilix", targets: ["Tilix"])
    ],
    dependencies: [
        // SwiftTerm добавится в M03 — пока НЕ подключать
    ],
    targets: [
        .executableTarget(
            name: "Tilix",
            dependencies: [],
            path: "Sources/Tilix",
            resources: [
                .copy("../../Resources/schemes"),
                // icons optional
            ]
        ),
        .testTarget(
            name: "MilixTests",
            dependencies: ["Tilix"],
            path: "Tests/MilixTests"
        )
    ]
)
```

**Внимание:** путь resources в SPM часто делают как `Resources` внутри target. Если `.copy("../../Resources/schemes")` неудобен — положи схемы в `Sources/Tilix/Resources/schemes` и укажи `.copy("Resources/schemes")`. Зафиксируй фактический путь в `_STATUS.md`.

### Шаг 4 — `Constants.swift` (минимальный)

Порт из `constants.d` **только**:

```swift
enum Constants {
    static let applicationID = "com.gexperts.Tilix"
    static let applicationName = "Tilix"
    static let applicationVersion = "1.9.7-macOS.0" // port versioning
    static let applicationAuthor = "Gerald Nunn"
    static let configFolderName = "tilix"
    static let applicationSupportSubpath = "Tilix"
}
```

Остальные константы (CSS, GTK versions, action prefixes) — в M02/M07. Не копируй GTK-specific.

### Шаг 5 — App shell

`AppDelegate.swift`:

- `@main` class `MilixApp: NSObject, NSApplicationDelegate`.
- В `applicationDidFinishLaunching`:
  - создать `NSWindow` (800×600), title `"Tilix"`;
  - contentView = простой `NSTextField` / `NSTextView` с текстом `Tilix for Mac — scaffold (M01)`;
  - `makeKeyAndOrderFront`;
  - `NSApp.setActivationPolicy(.regular)`;
  - `NSApp.activate(ignoringOtherApps: true)`.
- Меню: стандартное Edit/Quit достаточно (`NSApp.mainMenu` минимальный).

`main.swift` не нужен, если используется `@main`.

### Шаг 6 — Скопировать schemes

```bash
mkdir -p Sources/Tilix/Resources/schemes
cp ../tilix/data/schemes/*.json Sources/Tilix/Resources/schemes/
```

(или в `Resources/schemes` на корне — как решили в шаге 3).

Список ожидаемых файлов:

- `base16-twilight-dark.json`
- `linux.json`
- `material.json`
- `monokai.json`
- `orchis.json`
- `solarized-dark.json`
- `solarized-light.json`
- `tango.json`
- `yaru.json`

### Шаг 7 — Иконки (best-effort)

Скопировать из `../tilix/data/resources/icons/` хотя бы:

- `tilix-add-horizontal-symbolic*`
- `tilix-add-vertical-symbolic*`

Если SVG неудобны в AppKit без конвертации — скопировать PNG 32×32. Не блокировать веху на полной иконке приложения (app icon — M12).

### Шаг 8 — Smoke test

`Tests/MilixTests/SmokeTests.swift`:

```swift
import XCTest
@testable import Tilix

final class SmokeTests: XCTestCase {
    func testConstants() {
        XCTAssertEqual(Constants.applicationID, "com.gexperts.Tilix")
        XCTAssertFalse(Constants.applicationName.isEmpty)
    }
}
```

**Замечание:** `@testable import` для executable target в SPM иногда требует библиотечный target. Если тест не линкуется:

- Вынести `Constants` в library target `MilixCore`, а `Tilix` executable зависит от него.

**Предпочтительно сразу (рекомендация):**

```
targets:
  .target(name: "MilixCore", path: "Sources/MilixCore"),
  .executableTarget(name: "Tilix", dependencies: ["MilixCore"], path: "Sources/MilixApp"),
  .testTarget(name: "MilixTests", dependencies: ["MilixCore"])
```

Тогда домен и UI разделяются с первого дня. Обнови дерево из `PORT_PLAN.md` фактически так:

- `Sources/MilixCore/` — Constants, позже Settings/Session domain
- `Sources/MilixApp/` — AppDelegate, позже Window/Terminal UI

Зафиксируй выбранную структуру в `_STATUS.md` и **больше её не меняй** без ревью.

### Шаг 9 — Сборка

```bash
cd tilix_for_mac
swift build
swift test
```

Ожидание: успех. Запуск:

```bash
swift run Milix
```

Должно открыться окно (на headless CI может упасть — локально на Mac обязательно проверить).

### Шаг 10 — `.gitignore`

```
.build/
.swiftpm/
*.xcodeproj/xcuserdata/
*.xcworkspace/xcuserdata/
DerivedData/
.DS_Store
```

---

## 4. Mapping (D → Swift) этой вехи

| Linux | Swift |
|---|---|
| `APPLICATION_ID` | `Constants.applicationID` |
| `APPLICATION_NAME` | `Constants.applicationName` |
| `APPLICATION_VERSION` | `Constants.applicationVersion` |
| `APPLICATION_CONFIG_FOLDER` | `Constants.configFolderName` |
| `main()` / `Tilix` app start | `MilixApp` / `AppDelegate` |
| `data/schemes/*.json` | `Resources/schemes/*.json` |

---

## 5. Acceptance Criteria

- [ ] `swift build` успешен.
- [ ] `swift test` успешен (хотя бы `testConstants`).
- [ ] Приложение запускается и показывает окно-заглушку.
- [ ] Все 9 JSON schemes на месте как resource.
- [ ] `LICENSE`, `CREDITS.md`, `README.md`, `_STATUS.md` существуют.
- [ ] Структура каталогов соответствует выбранному варианту Core/App и описана в `_STATUS.md`.
- [ ] SwiftTerm **ещё не** добавлен (это M03).
- [ ] Код Linux в `../tilix` не изменён.

---

## 6. Запрещено в M01

- Подключать SwiftTerm, KeyboardShortcuts и любые UI-библиотеки.
- Портировать `terminal.d` / `session.d`.
- Писать Preferences UI.
- Менять `PORT_PLAN.md` без необходимости.

---

## 7. Handoff для ревью

В `_STATUS.md` указать:

- выбранный layout targets (Core+App или monolithic);
- путь к schemes resource;
- результат `swift build` / `swift test`;
- скриншот или текстовое подтверждение запуска окна.

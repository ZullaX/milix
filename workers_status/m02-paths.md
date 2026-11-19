# M02 — Paths & Title Variables

STATUS: DONE
ROLE: worker-implement
FILES: tilix_mac/tilix_for_mac/Sources/MilixCore/Platform/Paths.swift, tilix_mac/tilix_for_mac/Sources/MilixCore/Constants/Constants.swift, tilix_mac/tilix_for_mac/Sources/MilixCore/Settings/TitleFormatter.swift, tilix_mac/tilix_for_mac/Tests/MilixTests/PathsTests.swift, tilix_mac/tilix_for_mac/Tests/MilixTests/TitleFormatterTests.swift
DONE:
- Paths.swift: enum Paths с baseURL из PathConfiguration.current.applicationSupport; lazy create директорий profilesDir/schemesDir; bookmarksFile; bundledSchemes через Bundle.module с fallback; инъекция PathConfiguration.current для тестов.
- Constants.swift (Constants/Constants.swift): enum Constants (M01, без изменений полей); 3 новых enum: TerminalTitleVariable (12 case, из VARIABLE_TERMINAL_*), SessionTitleVariable (3 case, из VARIABLE_TERMINAL_COUNT/NUMBER/ACTIVE_TITLE), WindowTitleVariable (4 case, из VARIABLE_APP/SESSION_NAME/NUMBER/COUNT) + AllTitleVariable (union, 22 case). rawValue без `${...}`.
- TitleFormatter.swift: статичная pure-функция expand(_ template:values:), заменяет ${name} через NSRegularExpression; неизвестные переменные оставляет нетронутыми; без I/O, без зависимостей от системы.
- PathsTests: setUp подменяет PathConfiguration.current на temp UUID-каталог; 6 тестов: создание profilesDir/schemesDir, подpath-проверки, bookmarksFile под базой, bundledSchemes структура, lazy-create base.
- TitleFormatterTests: 13 тестов — подстановка title/directory/hostname/username/multi/status.*/terminalCount/appName/sessionName, неизвестные ${foo} сохранены, mixed known+unknown, нет переменных → как есть, пустой шаблон, пустое значение, покрытие всех случаев CaseIterable по группам.

LEFT: Нет. Верификацию сборки/тестов (swift test) проводит verify-агент.
FACTS:
- Linux VAR_* источники: tilix/source/gx/tilix/constants.d (строчки 122-187), customtitle.d справочно для формата ${name}.
- 12 terminal: title, iconTitle, id, directory, columns, rows, hostname, username, process, status.readonly, status.silence, status.input-sync.
- 3 session: terminalCount, terminalNumber, activeTerminalTitle.
- 4 window: appName, sessionName, sessionNumber, sessionCount.
- Total AllTitleVariable cases: 22 (union, без дубликатов).
- PathConfiguration.current mutable static var — подменяется в тестах.
- bundledSchemes единственный читает Bundle.module; всё остальное — путь от PathConfiguration.
- Съем: оригинальный Constants.swift (Sources/MilixCore/Constants.swift) не тронут, новый Constants.swift создан в поддиректории Sources/MilixCore/Constants/Constants.swift.

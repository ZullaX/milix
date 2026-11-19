# M02 — Dedup Constants.swift (конфликт дубликата в MilixCore)
STATUS: DONE
ROLE: worker-implement
FILES: tilix_for_mac/Sources/MilixCore/Constants.swift
DONE:
- Удалён дублирующий файл `tilix_for_mac/Sources/MilixCore/Constants.swift` (старый, M01)
- Оставлен единственный источник `enum Constants` + title enum-ы в `tilix_for_mac/Sources/MilixCore/Constants/Constants.swift` (M02, надмножество)
- Оба файла содержали идентичный `enum Constants` с полями applicationID, applicationName, applicationVersion, applicationAuthor, configFolderName, applicationSupportSubpath
- SPM генерировал одинаковый Constants.stringsdata из обоих файлов — ошибка «Multiple commands produce .../Constants.stringsdata» устранена
- Все внешние ссылки на `Constants.*` (Paths.swift, AppSettings.swift, KeybindingsStore.swift, SmokeTests.swift) резолвятся по имени enum в модуле — после удаления корректно указывают на оставшийся файл
LEFT:
- Сборка/тесты — запускает worker-verify
FACTS:
- Удалённый файл: `Sources/MilixCore/Constants.swift` — `enum Constants` (7 static let)
- Оставшийся файл: `Sources/MilixCore/Constants/Constants.swift` — `enum Constants` (7 static let) + TerminalTitleVariable (12 case) + SessionTitleVariable (3 case) + WindowTitleVariable (4 case) + AllTitleVariable (22 case)
- Использования Constants.* в коде: Paths.swift → applicationSupportSubpath; AppSettings.swift → applicationID; KeybindingsStore.swift → applicationID; SmokeTests → applicationID, applicationName

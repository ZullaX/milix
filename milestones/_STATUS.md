# Port status

Обновляет **исполнитель** в конце каждой вехи. Ревьюер сверяет с Acceptance Criteria MD вехи.

| Milestone | Status | Date | Notes |
|-----------|--------|------|-------|
| M01 | Done | 2026-11-19 | Scaffold готов: SPM Core+App, окно-заглушка, 9 schemes, дым-тест зелёный |
| M02 | Done | 2026-11-19 | Settings/Profiles/ColorSchemes домен: build+test зелёный (53 теста), схемы перенесены в MilixCore |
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

## Build layout

- **Targets:** `MilixCore` (library), `Tilix` (executable), `MilixTests` (test target)
- **Schemes resource path:** `Sources/MilixCore/Resources/schemes`
- **Layout:** Core + App (рекомендовано в M01 шаг 8)
- **Last `swift build`:** OK 2026-11-19
- **Last `swift test`:** OK (53 passed: ProfileStore 27, ColorSchemeStore 10, Paths 6, TitleFormatter 17) 2026-11-19

## Blockers

_None yet._

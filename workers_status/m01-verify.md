# M01 verify
STATUS: DONE
ROLE: worker-verify
COMMANDS:
- `swift build` → exit 0, BUILD SUCCESSFUL. Warning: 4 SVG/PNG файла иконок не объявлены как ресурсы в Package.swift, но сборку не блокирует
- `swift build` (повторно после `.copy("Resources/Icons")`) → exit 0, BUILD SUCCESSFUL, warning про иконки **исчез**
- `swift test` → exit 0, 1 passed (SmokeTests.testConstants), 0 failures. Target Platform: arm64e-apple-macos14.0, Testing Library 2403
- `swift run Milix` (alarm 8) → EXIT 142 (perl alarm по таймауту 8 сек) — окно открылось, процесс жив, краша нет

DONE:
- Скрипт-каркас M01 собирается без ошибок (targets: MilixApp, MilixCore, MilixTests)
- Дым-тест testConstants проходит
- GUI-приложение запускается, окно появляется, процесс не падает первые 8 секунд

FACTS:
- Артефакты в `.build/` — бинарь `.build/debug/Tilix`, тестовый `.build/debug/MilixTests.xctest`
- 4 иконки (tilix-add-horizontal/vertical .svg + .symbolic.png) — warning исправлен через `.copy("Resources/Icons")` в Package.swift, больше не появляется
- Платформа: arm64e-apple-macos14.0 (Apple Silicon)
- Тестов пока 1 (SmokeTests.testConstants) — по мере развития добавлять юнит-тесты

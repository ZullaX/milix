# Port status

Обновляет **исполнитель** в конце каждой вехи. Ревьюер сверяет с Acceptance Criteria MD вехи.

| Milestone | Status | Date | Notes |
|-----------|--------|------|-------|
| M01 | Done | 2026-11-19 | Scaffold готов: SPM Core+App, окно-заглушка, 9 schemes, дым-тест зелёный |
| M02 | Done | 2026-11-19 | Settings/Profiles/ColorSchemes домен: build+test зелёный (53 теста), схемы перенесены в MilixCore |
| M03 | Done | 2026-11-27 | Интерактивный zsh, ввод, Copy/Paste, resize PTY и закрытие окна проверены AppKit-тестом. |
| M04 | Done | 2026-11-27 | Панель, профиль, действия, close/restart/hold, JSON-лист и аудит соответствия. Проверено 98 тестами, включая два AppKit-теста. |
| M05 | Done | 2026-11-27 | Дерево панелей, фокус, resize/drag, maximize, sync, JSON Tilix. Все 103 теста прошли. |
| M06 | Review | 2026-11-27 | Добавлен перенос живых терминальных панелей между окнами по замечанию пользователя. 105 тестов прошли. Жест перетаскивания доступен в новой сборке. |
| M07 | Review | 2026-11-27 | CLI, primary-процесс, меню, темы, маршрутизация и сочетания клавиш. 109 тестов прошли. Сборка запущена для проверки интерфейса. |
| M08 | Review | 2026-11-27 | Настройки, редактор профилей, схемы и переназначение сочетаний. 110 тестов прошли. Сборка запущена для проверки интерфейса. |
| M09 | Review | 2026-11-27 | Поиск, расширенная вставка, ссылки, закладки, Keychain и экспорт. 116 тестов прошли на встроенном дисплее. Сборка доступна для пробы. |
| M10 | Review | 2026-11-27 | Открытие и сохранение, недавние файлы, перенос и отстыковка, синхронизация байтов. 119 тестов прошли. Сборка доступна для пробы. |
| M11 | Review | 2026-11-27 | Quake, Carbon hotkey, OSC 133, монитор процесса и тишины, UserNotifications. 124 теста прошли. Системный баннер доступен для ручной проверки. |
| M12 | Review | 2026-11-27 | Триггеры, метки, автопрофили, фон, en/ru, подписанная release-сборка. [Аудит и ручные проверки](M12_PARITY_REPORT.md). |

## Build layout

- **Targets:** `MilixCore` (library), `Tilix` (executable), `MilixTests` (test target)
- **Schemes resource path:** `Sources/MilixCore/Resources/schemes`
- **Layout:** Core + App (рекомендовано в M01 шаг 8)
- **Last build:** OK 2026-11-27, SwiftPM native
- **Last test:** OK 2026-11-27, 142 tests including AppKit and Keychain smoke

## M03 verification

- [x] Сборка и тесты через SwiftPM с `--build-system native`.
- [x] Запуск приложения открывает интерактивный login zsh с PTY, `TERM`, `COLORTERM` и `TILIX_ID`.
- [x] AppKit-тест проверяет ввод, Copy/Paste, изменение строк и столбцов через `stty size` и остановку движка при закрытии окна.
- [ ] Визуальная проверка цветов и шрифта.

Запуск проверки: `TILIX_RUN_APPKIT_SMOKE=1 swift test --build-system native --filter TerminalIntegrationTests`.

## Сборочная система

На машине проверки Metal Toolchain отсутствует. `scripts/build_app.sh` автоматически выбирает SwiftPM native. Чистая release-сборка и запуск перемещённого подписанного пакета подтверждены.

# Отладка

Команды выполняются из корня проекта. Для GUI-тестов нужна активная графическая сессия macOS.

## Запуск и тесты

```bash
swift run Milix --group debug --preferences
swift test
TILIX_RUN_APPKIT_SMOKE=1 TILIX_TEST_DISPLAY=builtin swift test
```

`TILIX_TEST_DISPLAY` принимает `builtin`, имя дисплея или его числовой ID. Тестовые окна позиционируются на выбранном экране, а системный основной дисплей сохраняется. `--group` изолирует маршрутизацию запуска, поэтому отладочный вызов не попадёт в уже открытый экземпляр из другой группы. Для списка параметров запустите `swift run Milix --help`.

### Действия CLI по UUID

В нужной панели выполните `printf '%s\n' "$TILIX_ID"`, затем передайте полученный UUID
команде для уже запущенного Milix. Если экземпляр запущен с `--group`, укажите ту же группу.

```bash
swift run Milix --action terminal-read-only --terminal-uuid "$uuid"
```

Команда ищет панель во всех окнах и сеансах этого экземпляра. Добавьте
`--focus-window`, чтобы поднять окно панели. Поддерживается и написание Tilix `--terminalUUID`.

Удалённый `--action` ждёт подтверждения от экземпляра. Код `0` означает,
что действие выполнено. При неизвестной цели или ошибке маршрута команда
возвращает `1` и пишет причину в stderr. Код дочерней команды доступен в PTY.

Проверка Quake в настоящем полноэкранном Space временно переводит тестовое
окно в полноэкранный режим. В интерактивной сессии её можно включить флагом
`TILIX_RUN_FULLSCREEN_SMOKE=1` и фильтром `testQuakeAppearsInAnActualFullScreenSpace`.

### Целевые прогоны

```bash
swift test --filter TerminalIntegrationTests.testLivePTYDecodesANSI256AndTrueColor
swift test --filter TerminalIntegrationTests.testScrollbarRepresentsEachPanesHistory
TILIX_RUN_APPKIT_SMOKE=1 TILIX_TEST_DISPLAY=builtin swift test --filter AppWindowIntegrationTests
TILIX_RUN_APPKIT_SMOKE=1 TILIX_TEST_DISPLAY=builtin swift test --filter SessionFileIntegrationTests
TILIX_RUN_APPKIT_SMOKE=1 TILIX_TEST_DISPLAY=builtin swift test --filter QuakeIntegrationTests
swift test --filter InstallerCleanupTests
```

Для установленного `htop` можно запустить проверку цвета с реальным PTY:

```bash
NO_COLOR=1 TILIX_TEST_HTOP="$(command -v htop)" swift test \
  --filter TerminalIntegrationTests.testHtopProducesColoredCellsInNewPTY
```

Для тестов Связки ключей задайте `TILIX_RUN_KEYCHAIN_SMOKE=1`. Для сквозного теста вставки пароля также нужен `TILIX_RUN_APPKIT_SMOKE=1`. Проверяйте число пропущенных тестов в отчёте XCTest.

Если SwiftPM выдаёт ошибку на `Shaders.metal`, см. [варианты сборки](releasing.md#сборка).

## От симптома к воспроизведению

| Симптом | Что проверить |
| --- | --- |
| Неправильный ввод или вставка | Воспроизведите через оболочку с `od -An -tx1`. Проверьте цепочку от AppKit через `SwiftTermEngine` до PTY, профиль кодировки и режим «только чтение». |
| `htop` монохромный | В проблемной панели проверьте `TERM`, `COLORTERM` и `NO_COLOR`. Milix исключает унаследованный `NO_COLOR` при создании PTY. Оболочка или команда могут задать его явно. Для проверки ANSI используйте команду ниже. |
| Белый фон при тёмном окне | Проверьте «Использовать цвета темы» в профиле. Сверьте фактическую тему окна и разрешённые цвета в `TerminalViewController.applyColors`. Прогон `TerminalAppearanceTests` проверяет смену темы. |
| Не видна полоса прокрутки | Проверьте настройку профиля, обычный буфер и объём вывода. Запустите `seq 500` в одной панели и сравните с соседней. Для полноэкранного приложения с альтернативным буфером история может быть недоступна. |
| Нет текста в миниатюре или меняется геометрия | Откройте боковую панель и сравните `stty size` до и после. Для миниатюры проверяйте пиксели текста отдельно от цвета фона. См. `AppWindowIntegrationTests`. |
| Синхронный ввод идёт не во все панели | Проверьте режим сеанса, кнопку участия каждой панели и её режим «только чтение». В тестовом сеансе можно напечатать `echo "$TILIX_ID"`, чтобы увидеть, в каких PTY команда выполнилась. |
| Проблема с переносом или восстановлением | Зафиксируйте, был ли это живой перенос или открытие файла. При живом переносе сверяйте PID и фокус, при открытии файла — дерево разбиений, каталог и профиль. |
| Quake работает из кода, но не по клавише | Проверьте регистрацию глобального сочетания и конфликт с другим приложением. Вызов из другого приложения и переход между Spaces проверяются вручную. |

Проверка базового ANSI, 256 цветов и RGB:

```bash
printf '\033[31mANSI\033[0m \033[38;5;202m256\033[0m \033[38;2;80;190;255mRGB\033[0m\n'
```

Для проблем со стартом, Finder Services и типами файлов проверяйте собранный `.app`. Запуск через SwiftPM удобен для отладки движка, а регистрацию служб и ассоциаций задаёт `Info.plist` бандла.

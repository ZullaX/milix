# M12 — Аудит паритета Tilix

Матрица соответствует §6 `PORT_PLAN.md`. Done означает, что реализация и указанные свидетельства найдены. Ручная проверка приведена отдельно. Partial сопровождается конкретной задачей ниже.

| № | Feature | Статус | Свидетельство и замечания |
|---|---|---|---|
| 1 | Horizontal/vertical split | Done | `SessionController`, `SplitNode`, `TerminalIntegrationTests`. |
| 2 | Add right / down / auto | Done | `AppWindowController.performAction`, `SessionController.addAuto`, `SplitNodeTests`. |
| 3 | Resize panes (keyboard + drag) | Done | `SessionLayoutView`, `SessionController.resize`, живой тест AppKit. |
| 4 | Close / maximize terminal | Done | `SessionController`, `TerminalIntegrationTests`. |
| 5 | Multiple sessions (tabs) | Done | `SessionTabBarView`, `AppWindowIntegrationTests`. |
| 6 | Session sidebar | Done | `SidebarViewController` отображает миниатюры раскладки. `AppWindowIntegrationTests` проверяет обновление миниатюры неактивного сеанса без его выбора. |
| 7 | Sync input across terminals | Done | `SessionController`, живой тест вывода трёх PTY в `TerminalIntegrationTests`. |
| 8 | Save / load session JSON | Done | `SessionFileService`, `SessionSerializerTests`, `SessionFileIntegrationTests`. Подписанный пакет открыл файл `.tilix` через Launch Services с двумя панелями исходного сеанса. |
| 9 | Custom titles + variables | Done | `TitleFormatter`, `TitleFormatterTests`. Живой тест OSC 7 проверяет обновление окна и вкладки по данным активной панели при фиксированном заголовке терминала. |
| 10 | Color schemes from JSON files | Done | `ColorSchemeStore`, `ColorSchemeStoreTests`, `PreferencesIntegrationTests`. |
| 11 | Profiles + default profile | Done | `ProfileStore`, `ProfileStoreTests`, `PreferencesIntegrationTests`. |
| 12 | Transparency | Done | `TerminalViewController.updateTransparency`, `SwiftTermEngine.setBackgroundOpacity`. `TerminalIntegrationTests` проверяет окно со смешанными профилями и изменение при разворачивании панели. Визуальная проверка остаётся. |
| 13 | Background image | Done | `TerminalBackgroundView`, четыре режима рисования проверены в `M12ParityTests`. |
| 14 | Quake / drop-down | Done | `QuakeController`, `GlobalHotKey`, `QuakeIntegrationTests`. |
| 15 | Custom hyperlinks | Done | `HyperlinkMatcher`, `HyperlinkCoordinator`, `TerminalExtrasTests`. |
| 16 | Automatic profile switch | Done | `AutomaticProfileSwitcher`, живой OSC 7 и смена цвета без замены PTY в `M12ParityTests`. |
| 17 | Notifications on process complete | Done | `ActiveProcessTracker`, `UserNotificationsGateway`, доставка в тестовый получатель в `QuakeIntegrationTests`. |
| 18 | Triggers | Partial | Реализованы обработчики девяти действий; живым тестом проверено обновление метки. TODO P1. |
| 19 | Badges | Done | `BadgeRendererModel`, `BadgeOverlayView`, обновление по триггеру, цвет, шрифт и позиция в `M12ParityTests`. |
| 20 | Bookmarks | Done | `BookmarkManager`, `BookmarkChooser`, `TerminalExtrasTests`. |
| 21 | Password manager insert | Done | `PasswordStore`, `PasswordPicker`, живой тест Keychain и PTY в `TerminalExtrasTests`. |
| 22 | Search find next/prev | Done | `SearchBarView`, живой поиск в `TerminalExtrasTests`. |
| 23 | Advanced paste / unsafe paste | Done | `AdvancedPasteTransformer`, `TerminalExtrasTests`, `TerminalIntegrationTests`. |
| 24 | Copy on select, zoom, read-only, reset | Done | `TerminalViewController`, `TerminalIntegrationTests`. Control-прокрутка меняет размер живого PTY и ограничена областью панели. |
| 25 | Full keybindings customization | Done | 85 маршрутов macOS из схемы, `ShortcutManager`, `KeybindingsPreferencesView`, `ApplicationStartupTests`. |
| 26 | CLI flags (`-w`, `-s`, `-q`, profile, working-dir…) | Done | `CommandLineParams`, `SingleInstanceCoordinator`, `ApplicationStartupTests`, `QuakeIntegrationTests`. |
| 27 | DnD rearrange / detach to window | Done | `SessionTabBarView`, `TerminalDragHeader`, `SessionFileIntegrationTests` подтверждает появление и движение окна и перенос живого PTY. Ручная проверка двух типов перетаскивания остаётся. |
| 28 | Focus-follow-mouse | Done | `TerminalChromeView` и `TerminalViewController` переводят фокус на PTY при входе указателя. |
| 29 | Encodings menu | Partial | Профиль и меню переключают поддерживаемые кодировки PTY. В `TerminalCharsetTests` проверены Windows-1251, UTF-8 и разбитая между блоками последовательность Shift JIS. TODO P2. |
| 30 | i18n | Partial | Ресурсы en и ru покрывают главное меню, меню сеанса и терминала, общие настройки, редактор профилей и основные диалоги поиска, вставки, переименования, закладок и Keychain, а также уведомления о тишине и завершении команд. TODO P3. |
| 31 | Nautilus integration | N/A | Nautilus отсутствует на macOS. Сервис Finder «Open in Tilix» открывает папки. `SessionFileIntegrationTests` подтверждает рабочий каталог живого PTY и проверку входных файлов. |

## Проверка сборки

Чистая release-сборка прошла без ручного выбора сборочной системы. Подписанный release-пакет перемещён в другой каталог и запущен через Launch Services при временно недоступных ресурсах сборочного каталога. WindowServer показал окно 800×632, дочерний интерактивный zsh запущен. `codesign --verify --deep --strict` прошёл, `--version` вернул `1.9.7-macOS.1`.

Финальный прогон на встроенном дисплее с реальными PTY и Keychain прошёл: 142 из 142. При преждевременном нулевом статусе от SwiftTerm выход дочернего процесса подтверждается повторным неблокирующим `waitpid`. Тест удерживает дочерний процесс живым во время первой проверки и подтверждает возврат фактического статуса 9. Стресс-тест проверил освобождение всех 20 контроллеров и завершение и сбор статуса всех 20 дочерних оболочек после закрытия сеансов. В продуктивном коде SwiftTerm импортируется только в `SwiftTermEngine`. Round-trip файла сеанса проверяют тесты с исходным JSON Tilix. Базовый поиск распространённых форматов токенов и закрытых ключей в исходниках и тестах совпадений не дал.

## Расхождения

- P1. Многострочные совпадения работают между порциями PTY, включая обновление метки в живом тесте. Приглашения без переноса строки проверяются после паузы вывода. Для учёта сложной перерисовки обычного экрана потребуется диапазон отрисованных ячеек SwiftTerm. Ограничения описаны в `M12_TRIGGER_FORMAT.md`.
- P2. Кодировки с состоянием ISO-2022 и кодировки, в которых символы пересекаются с терминальными управляющими байтами, пока не доступны. Поддерживаемый список строится из кодеков macOS, которые сохраняют ASCII в обе стороны. Shift JIS использует вариант CP932.
- P3. Дополнить английский и русский перевод оставшихся динамических подписей и сообщений. Добавить конвертер каталогов gettext для других языков.
- Удалённый каталог OSC 7 сохраняется для заголовков и автопрофиля. Локальные разделения, команды и сохранение сеанса используют последний существующий локальный каталог. Если каталог в импортированном сеансе отсутствует, панель запускается из домашней папки.
- Настройка «Задавать переменные прокси» добавляет параметры вручную настроенных прокси macOS в окружение новых процессов PTY. Тесты проверяют IPv6, приоритет существующего окружения и список исключений. PAC и обнаружение прокси не преобразуются в переменные окружения.
- Настройка «Скрывать указатель при вводе» подключена к клавиатурному вводу в активной панели. Визуальная проверка появления указателя при движении мыши ожидает ручного прогона.
- Масштаб высоты ячейки меняет межстрочный интервал и число видимых строк без изменения шрифта. Масштаб ширины ячейки остаётся расхождением: SwiftTerm 1.19 вычисляет ширину по ширине глифа и не предоставляет отдельной настройки.
- Настройки Backspace и Forward Delete применяются к активному PTY без перезапуска. Живой тест фиксирует байты ASCII Backspace, настройки TTY и автоматической последовательности Delete. Модификаторы и протокол Kitty обрабатываются штатным путём SwiftTerm.
- `TerminalIntegrationTests` проверяет цвет текста и фон выделения на живой панели при применении профиля и возврат к системным цветам при выключении настройки.
- `TODO(parity)` в исходниках. `SwiftTermEngine.applyPalette` не применяет отдельный цвет жирного начертания VTE. В режиме «Неограниченная история» буфер SwiftTerm растёт по мере заполнения. `TerminalIntegrationTests` подтверждает сохранение первой строки после изменения ширины и вывода ещё 101 000 строк, а также возврат к заданному лимиту.

## Сочетания клавиш

В исходном GSettings 86 ключей. Все 86 присутствуют в `KeybindingsStore`. 63 имеют назначение по умолчанию. 85 связаны с реализациями macOS, среди них индексные переключения терминалов и сеансов, четыре направления фокуса и четыре направления изменения размера. Единственный ключ без маршрута — `nautilus-open`.

## Ручной smoke checklist

«Авто» указывает на покрытие тестами. Pass и Fail резервируются для фактически выполненной ручной проверки.

1. Запуск приложения из Finder, сразу виден терминал — окно и zsh подтверждены через Launch Services, двойной клик ожидает ручную проверку.
2. Закрыть окно и снова открыть Tilix — ожидает ручную проверку.
3. Ввести команду и текст с кириллицей — авто для UTF-8 и Windows-1251, включая проверку цвета курсора в светлом профиле. Ручная проверка ожидает.
4. Скопировать выделение и вставить текст — авто.
5. Изменить размер окна и проверить `stty size` — авто.
6. Разделить терминал вправо — авто.
7. Разделить терминал вниз и автоматически — авто.
8. Потянуть разделитель — авто.
9. Переключить фокус между панелями — авто.
10. Развернуть панель и восстановить раскладку — авто.
11. Закрыть терминал в каждом режиме close/restart/hold — авто.
12. Открыть несколько вкладок и сменить активную — авто.
13. Переименовать вкладку двойным кликом — ожидает ручную проверку.
14. Переставить вкладку и утащить её за пределы окна — авто для отстыковки, ручная проверка ожидает.
15. Перетащить шапку отдельного терминала между окнами — авто для переноса модели, ручное перетаскивание ожидает.
16. Синхронизировать ввод между панелями — авто.
17. Сохранить JSON, открыть и проверить раскладку — авто.
18. Создать профиль и переключить схему — авто.
19. Изменить сочетание клавиш и применить — авто.
20. Проверить Quake глобальной клавишей при активном другом приложении — регистрация проверена тестом, физическое нажатие ожидает.
21. Проверить появление системного баннера фонового процесса — проверен получатель, системный баннер ожидает.
22. Найти слово и перейти к следующему и предыдущему совпадению — авто.
23. Вставить многострочный текст через расширенную вставку — авто преобразования, интерфейс ожидает.
24. Открыть пользовательскую ссылку — авто разбора, фактическое открытие из UI ожидает.
25. Добавить и открыть закладку — авто модели, интерфейс ожидает.
26. Вставить тестовую запись Keychain — авто.
27. Подать OSC 7 и проверить, что профиль переключается на том же PTY — авто.
28. Задать триггер метки и проверить текст, цвет и положение — авто.
29. Включить прозрачность и проверить четыре режима изображения — авто рисования, смешивание с PTY ожидает ручную проверку.
30. Открыть и закрыть 20 терминалов и проверить освобождение контроллеров и дочерних процессов — авто.

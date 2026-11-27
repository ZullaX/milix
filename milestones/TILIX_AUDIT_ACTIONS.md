# Инвентарь действий Tilix

Оригинал `46b6a7c6`, порт `f3727a0`. Сверены регистрации действий, включая создаваемые циклами, меню, обработчики AppKit и маршруты сочетаний и CLI. Имя слева записано в синтаксисе GTK. В Swift `ActionRouter.execute` преобразует точку в дефис. Нативный селектор меню может иметь реализацию без маршрута по имени.

**Есть** означает, что обработчик подключён. **Частично** означает конкретное отличие в поведении или способе вызова. **Нет** означает, что обработчик требуемого действия не найден. **Служебное** обозначает действие внутреннего интерфейса или debug-сборки. Ссылки на тесты отражают найденное покрытие в коде. Новый прогон при составлении списка не проводился. Пометка «маршрут» означает проверку доставки и не подтверждает результат каждой команды.

## Приложение

Оригинал регистрирует действия в `source/gx/tilix/application.d:167–218`. Порт использует `Sources/MilixApp/AppDelegate.swift:214–228`, `App/ActionRouter.swift:10–22` и `App/MainMenuBuilder.swift`.

- `app.new-session` — **частично**. Маршрут вызывает `AppWindowController.newSession`, каталог наследуется. Оригинал наследует исходный профиль и позволяет назвать сеанс при создании; порт предлагает только профиль, предварительно выбирая глобальный. `AppWindowIntegrationTests` проверяет создание и диалог.
- `app.new-window` — **частично**. Маршрут вызывает `AppDelegate.createWindow()` без параметров исходной панели. Оригинал наследует рабочий каталог и профиль активного терминала. Проверка — открыть новое окно из панели с другим профилем и cwd.
- `app.preferences` — **есть**. Открывает `PreferencesWindowController`. Покрытие — `PreferencesIntegrationTests.testPreferencesWindowAndProfileSchemePersistence`.
- `app.shortcuts` — **есть**. Открывает `ShortcutsWindowController`. Редактирование сочетаний проверяется отдельно от интерфейса справки.
- `app.about` — **частично**. Есть селектор `AppWindowController.showAbout` в меню. Одноимённого маршрута `ActionRouter` нет.
- `app.quit` — **частично**. Меню вызывает `NSApplication.terminate`, а `AppDelegate.applicationShouldTerminate` проводит закрытие. Одноимённого маршрута `ActionRouter` нет.
- `app.activate-session` — **нет**. Оригинал перебирает окна и активирует сеанс с заданным UUID. Порт имеет локальный `AppWindowController.activateSession`, но не регистрирует общий маршрут. Уведомления macOS также не восстанавливают конкретную вкладку.
- `app.activate-terminal` — **нет**. Оригинал перебирает окна и фокусирует панель с заданным UUID. Порт ищет UUID только внутри активного сеанса для выполнения терминального действия, без поиска и активации по всем окнам.
- `app.command` — **служебное**. Оригинальный путь отправляет параметры в GApplication. Порт передаёт `CommandLineParams` через `SingleInstanceCoordinator` и `AppDelegate.handleLaunch`. Покрытие — `ApplicationStartupTests.testSingleInstanceQueueAndModeRouting`.

## Окно

Оригинал — `source/gx/tilix/appwindow.d:438–508`. Порт — `Sources/MilixApp/Window/AppWindowController.swift:715–774`.

- `win.switch-to-session-0`, `-1`, `-2`, `-3`, `-4`, `-5`, `-6`, `-7`, `-8`, `-9` — **частично**. Зарегистрированы все десять. В оригинале `1` выбирает первую вкладку, `9` девятую, `0` десятую. В порте `actionIndex` возвращает суффикс как индекс массива, поэтому `0` выбирает первую, `1` вторую и так далее. `ApplicationStartupTests.testStoredShortcutsRouteToWindowAndTerminal` сейчас закрепляет поведение порта. При исправлении обновить тест и проверить границы на десяти вкладках.
- `win.switch-to-next-session` — **есть**. `nextSession → shiftSession(1)`. Покрытие порядка и выбора — `AppWindowIntegrationTests`.
- `win.switch-to-previous-session` — **есть**. `previousSession → shiftSession(-1)`. `ApplicationStartupTests` проверяет выбор предыдущей вкладки.
- `win.reorder-previous-session` — **есть**. `reorderSession` перемещает активный сеанс на позицию влево. Тесты правил вставки при переносе покрывают смежный сценарий.
- `win.reorder-next-session` — **есть**. Тот же обработчик перемещает активный сеанс вправо. Для обоих действий проверить границы из сочетаний.
- `win.fullscreen` — **есть**. `NSWindow.toggleFullScreen`. Нужна визуальная проверка взаимодействия с Spaces и Quake.
- `win.view-sidebar` — **частично**. Работает в режиме без вкладок. Панель в порте ложится поверх терминала, но открывается без скольжения и не показывает числовые счётчики уведомлений. `AppWindowIntegrationTests` проверяет геометрию, клавиатуру и фокус.
- `win.view-session-switcher` — **служебное**. Константа объявлена в оригинале, регистрация по этому имени не найдена. Реальный переключатель в режиме без вкладок вызывает `win.view-sidebar`.
- `win.gc` — **служебное**. Только `debug(GC)` в D; сборщик памяти не является пользовательской функцией порта Swift.

## Сеанс

Оригинал — `source/gx/tilix/appwindow.d:510–644`. Порт — `Sources/MilixApp/Window/AppWindowController.swift:715–774`, `Sources/MilixApp/Session/SessionController.swift` и `Sources/MilixCore/Session/SessionFileService.swift`.

- `session.add-right` — **есть**. Горизонтальное разбиение справа.
- `session.add-down` — **есть**. Вертикальное разбиение снизу.
- `session.add-auto` — **есть**. Выбор разбиения через `SessionController.addAuto`. Для всех трёх действий `ApplicationStartupTests` проверяет рост числа панелей, `SplitNodeTests` — структуру.
- `session.switch-to-terminal-0`, `-1`, `-2`, `-3`, `-4`, `-5`, `-6`, `-7`, `-8`, `-9` — **частично**. Все маршруты есть. GTK выбирает панели по их номерам `1…10`, где суффикс `0` означает 10. Swift использует порядок обхода дерева и индекс `0…9`. Даже простой список даёт сдвиг на единицу; после перепланировки порядок дерева и номер панели следует проверить отдельно. `ApplicationStartupTests` проверяет доставку для `0` и `1`, без утверждения о конечном фокусе.
- `session.switch-to-terminal-up`, `-down`, `-left`, `-right` — **есть**. `SessionController.focusDirection` использует геометрию панелей. `ApplicationStartupTests` проверяет маршрут влево и вправо.
- `session.resize-terminal-up`, `-down`, `-left`, `-right` — **есть**. `SessionController.resize` получает направление и шаг в 24 пункта. `TerminalIntegrationTests` проверяет размер живого PTY, `ApplicationStartupTests` — маршруты влево и вправо.
- `session.switch-to-next-terminal` — **есть**. `SessionController.focusNext`.
- `session.switch-to-previous-terminal` — **есть**. `SessionController.focusPrevious`. Оба маршрута проверяет `ApplicationStartupTests`.
- `session.close` — **есть**. `AppWindowController.closeSession` с подтверждением. `AppWindowIntegrationTests` проверяет запрос закрытия.
- `session.open` — **есть**. `chooseSessionFiles → openSession`. Импорт и повторное открытие проверяет `SessionFileIntegrationTests`. Прохождение системного выбора файла требует отдельного прогона.
- `session.save` — **есть**. `saveActiveSession(asCopy: false)`. Сериализацию и ассоциацию файла проверяет `SessionFileIntegrationTests`.
- `session.save-as` — **есть**. `saveActiveSession(asCopy: true)`. Проверить диалог, путь копии и последующую команду Save через меню.
- `session.name` — **есть**. `RenameSheet` обновляет имя сеанса. Ручная проверка — Return, кнопка подтверждения, Escape, непустой текст и переменные заголовка.
- `session.synchronize-input` — **есть**. `SessionController.synchronizeInput`; `TerminalIntegrationTests` проверяет вывод нескольких PTY.

## Терминал

Оригинал — `source/gx/tilix/terminal/actions.d:7–47`, регистрации и условия в `terminal/terminal.d:494–800`, меню в `terminal/terminal.d:450–485,1800–1850`. Порт — `Sources/MilixApp/App/ActionRouter.swift:24–40`, `Sources/MilixApp/Terminal/TerminalActionHandler.swift`, `TerminalViewController.perform` и `SwiftTermEngine.swift`.

### Поиск, выбор и буфер обмена

- `terminal.find` — **есть**. Открывает `SearchBarView`. Прямое открытие через меню проверить в запущенном приложении.
- `terminal.find-previous` — **есть**. `search(.backward)`. Живой поиск проверяет `TerminalExtrasTests.testFindForwardBackwardAndNoWrapInLiveTerminal`.
- `terminal.find-next` — **есть**. Тот же тест покрывает `search(.forward)` и поиск без циклического перехода.
- `terminal.copy` — **есть**. Выделение отправляется в системный буфер. `TerminalIntegrationTests` проверяет копирование.
- `terminal.copy-as-html` — **частично**. Порт добавляет экранированный текст в `<pre>`, исходные атрибуты ячеек в HTML не попадают. Оригинал делегирует форматирование VTE. Проверить копирование разноцветного блока и наличие пункта в контекстном меню.
- `terminal.paste` — **есть**. Обычная вставка и проверка многострочного текста. Проверяется с живым PTY в `TerminalIntegrationTests`.
- `terminal.paste-primary` — **частично**. Обе команды вставляют из одного буфера. Оригинал использует отдельный источник первичного выделения. Критерий — после копирования A и выделения B обычная вставка даёт A, первичная B.
- `terminal.advanced-paste` — **есть**. `AdvancedPasteViewController` и `AdvancedPasteTransformer`. `TerminalExtrasTests` проверяет обработку текста. Сочетания опций в самом диалоге проверить отдельно.
- `terminal.select-all` — **есть**. `SwiftTermEngine.selectAll`. Проверяется доставка сочетания в `ApplicationStartupTests`.
- `terminal.unselect-all` — **есть**. `SwiftTermEngine.unselectAll`. Нужна отдельная проверка эффекта из меню.
- `terminal.copy-link` — **нет**. В оригинале это контекстная команда ссылки. `HyperlinkCoordinator` порта не реализует копирование адреса.
- `terminal.open-link` — **частично**. `HyperlinkCoordinator.run` обрабатывает активацию ссылки. Контекстной команды над ссылкой и именованного маршрута нет. `TerminalExtrasTests` проверяет разбор правил, открытие из меню не проверялось.

### Вид, навигация и ввод

- `terminal.layout` — **есть**. Открывает `editOverrides` для локальных свойств панели. Формат сохранения проверяет `TerminalSerializationTests`, редактор требует прогона.
- `terminal.close` — **есть**. `requestClose` делегирует закрытие. `TerminalIntegrationTests` проверяет жизненный цикл PTY.
- `terminal.maximize` — **есть**. `terminalRequestMaximize` разворачивает панель сеанса. `ApplicationStartupTests` проверяет новое состояние.
- `terminal.read-only` — **есть**. `isReadOnly` блокирует ввод. Покрытие — `TerminalIntegrationTests`.
- `terminal.reset` — **есть**. `engine.reset(clear: false)`; команда может транслироваться при синхронизации.
- `terminal.reset-and-clear` — **есть**. `engine.reset(clear: true)`. Для обоих сбросов проверить отдельно сохранение или очистку истории через меню.
- `terminal.zoom-in` — **есть**. Увеличивает масштаб шрифта панели.
- `terminal.zoom-out` — **есть**. Уменьшает масштаб.
- `terminal.zoom-normal` — **есть**. Возвращает масштаб 1. `ApplicationStartupTests` проверяет доставку всех трёх команд; `TerminalIntegrationTests` проверяет изменение сетки от масштаба.
- `terminal.title-style` — **есть**. Циклически обновляет глобальную настройку Normal/Small/None. Проверить применение к другим окнам и однотерминальным сеансам.
- `terminal.scroll-up` — **есть**. `engine.scroll(lines: -1)`.
- `terminal.scroll-down` — **есть**. `engine.scroll(lines: 1)`.
- `terminal.page-up` — **есть**. `engine.scrollPage(up: true)`.
- `terminal.page-down` — **есть**. `engine.scrollPage(up: false)`. Для четырёх команд `ApplicationStartupTests` проверяет доставку, требуется проверка положения прокрутки.
- `terminal.previous-prompt` — **есть, требует проверки**. `engine.navigatePrompt(forward: false)` опирается на маркеры приглашений; без них команда сообщает об отсутствии цели.
- `terminal.next-prompt` — **есть, требует проверки**. `engine.navigatePrompt(forward: true)`. Обе команды проверить в реальном шелле с маркерами и без них, в том числе через историю.
- `terminal.toggle-margin` — **есть**. Обновляет колонку-ориентир. `ApplicationStartupTests` проверяет состояние.
- `terminal.sync-input-override` — **есть**. Переключает участие панели в синхронном вводе; для полного сценария проверить отключённую панель среди нескольких живых PTY.
- `terminal.insert-number` — **есть**. Вставляет номер панели в PTY. Проверить после переносов и удаления соседних панелей.

### Профиль, кодировка, файлы и системные действия

- `terminal.profile-select` — **частично**. Меню и сочетание профиля используют `selectProfile(id:)`, но соответствующий параметризованный идентификатор отсутствует в `ActionRouter`. `PreferencesIntegrationTests` и `M12ParityTests` покрывают связанные операции профиля.
- `terminal.profile-preference` — **частично**. `AppWindowController.performAction` открывает редактор текущего профиля. В подменю Profile нет прямого пункта «Edit Profile». Проверить вызов для панели с автопрофилем.
- `terminal.encoding-select` — **частично**. Подменю меняет кодировку живого PTY, параметризованного маршрута по имени нет. `TerminalCharsetTests` проверяет смену через меню. Дополнительные ограничения кодеков указаны в [основной сверке](TILIX_UPSTREAM_COMPARISON.md).
- `terminal.encoding-preference` — **нет**. В оригинале ведёт напрямую в редактор кодировок. Порт даёт изменить список через расширенные настройки. Пункта в терминальном подменю и маршрута нет.
- `terminal.save` — **есть**. `saveScrollback` предлагает сохранить вывод. Проверить сохранение истории и корректность текста после цветного вывода и изменения ширины.
- `terminal.insert-password` — **есть**. `PasswordPicker` и Keychain. `TerminalExtrasTests` проверяет передачу в живой PTY и отсутствие записи в буфер обмена.
- `terminal.select-bookmark` — **есть**. `BookmarkChooser` выбирает команду, которую порт передаёт в терминал. `TerminalExtrasTests` проверяет дерево закладок и данные. Сам выбор через окно требует прогона.
- `terminal.add-bookmark` — **есть**. `BookmarkEditor.add`, начальный каталог из панели. Тест закладок покрывает сохранение модели.
- `terminal.monitor-silence` — **есть**. `TerminalActivityMonitor`, доставка тестовому получателю в `QuakeIntegrationTests.testBackgroundShellSignalAndSilenceReachNotificationSink`. Системный баннер требует разрешения и ручной проверки.
- `terminal.file-browser` — **есть**. `NSWorkspace.open` открывает локальный каталог в Finder. `SessionFileIntegrationTests` покрывает обратный сценарий Finder → PTY. Прямой вызов отдельно проверить для локального каталога и SSH.

## Действия внутри диалогов

- Поиск `search.match-case`, `search.entire-word`, `search.match-regex`, `search.wrap-around` — **есть** через переключатели `SearchBarView`. Сверка регистрации — `source/gx/tilix/terminal/search.d:175–199`; живой тест непосредственно покрывает поиск без циклического перехода.
- Действия профиля `profile.delete`, `profile.clone`, `profile.default` — **есть** через `ProfileListView` и `ProfileStore`. Сверка регистрации — `source/gx/tilix/prefeditor/prefdialog.d:541–552`; хранение и дублирование — `ProfileStoreTests`.
- Команды `variables.terminal-00…11`, `variables.session-00…02` и `variables.window-00…03` — **нет**. Оригинал предлагает вставить переменную в позицию курсора и показывает списки по типу заголовка. В порте `TitleFormatter` расширяет токены, введённые вручную в текстовые поля. Источники — `source/gx/tilix/prefeditor/titleeditor.d:79–119`, `source/gx/tilix/constants.d:136–195`, `ProfileEditorView.swift`, `GlobalPreferencesView.swift`.
- `variables.help` — **нет**. Оригинал открывает справку по формату заголовка из того же меню.

## Действия порта и сочетания без прямого аналога

- `win.new-session` — пересылает локальному обработчику действие GTK `app.new-session`.
- `win.toggle-tabs` — меняет настройку вкладок из главного меню порта.
- `session.detach`, `terminal.detach` — нативные пункты перемещения в отдельное окно. В оригинале путь реализован жестами и обработчиками сеансов. `SessionFileIntegrationTests` и `AppWindowIntegrationTests` проверяют вызовы переноса PTY; визуальный жест требует отдельной проверки.
- `session.maximize` — дополнительное имя порта для разворота панели; оригинальное имя `terminal.maximize` тоже поддерживается.
- `app.toggle-quake` — меню, глобальная клавиша и CLI в порте. В оригинале режим вызывается отдельным запуском `--quake`. `QuakeIntegrationTests` проверяет глобальный обработчик и повторное появление прежнего PTY.
- `nautilus-open` — имя хранится в наборе GSettings сочетаний оригинала, но нет нативного GTK-сервиса Nautilus на macOS. Соответствующий пользовательский сценарий доступен через отдельную службу `FinderDirectoryService`.
- `--action` использует тот же `ActionRouter`. У опции выбора панели оригинальное имя `--terminalUUID` из `cmdparams.d`, порт принимает `--terminal-uuid`. Вариант написания оригинала и поиск цели в неактивном сеансе нужно проверять отдельно.

## Сверка 86 сочетаний из схемы

Сравнение множеств XML `com.gexperts.Tilix.Keybindings` и строковых значений Swift `KeybindingKey` даёт ровно **86 из 86 имён**. По группам это 4 `app-*`, 16 `win-*`, 29 `session-*`, 36 `terminal-*` и один `nautilus-open`. В XML 63 значения по умолчанию активны, 23 имеют значение `disabled`. Команды из меню и локальных диалогов, у которых нет ключа в этой схеме, расписаны выше отдельно.

Формулировка M12 «85 из 86» относится к **наличию статического маршрута по имени** в `ActionRouter`, действиях приложения или ветвях окна, включая циклические семейства. Единственное имя без маршрута — `nautilus-open`. Этот подсчёт включает два семейства по десять команд с несовпадающей нумерацией. Он также учитывает команды с частичной реализацией, например вставку первичного выделения. `ShortcutManager` отбрасывает конфликтующие и зарезервированные комбинации, поэтому число маршрутов не измеряет количество реально срабатывающих клавиш или полный функциональный паритет.

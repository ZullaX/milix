# Архитектура Milix

## Границы модулей

- [MilixCore](../Sources/MilixCore/) хранит модели, настройки, CLI, правила выбора профилей и форматы данных. Здесь проверяются разбор и сериализация независимо от окна.
- [Milix](../Sources/MilixApp/) связывает AppKit с MilixCore и SwiftTerm. Здесь находятся окна, фокус, меню, жизненный цикл PTY и интеграция macOS.
- [SwiftTerm 1.19.0](../Vendor/SwiftTerm/README.md) входит в репозиторий как локальный Swift-пакет. Патч Milix добавляет управление reflow независимо от истории и расчёт размера сетки по текущим метрикам ячейки.
- [MilixTests](../Tests/MilixTests/) покрывает модели и реальные сценарии. Часть тестов использует AppKit, PTY, системный буфер обмена или Связку ключей.

## Запуск и маршрутизация

1. [MilixApp.main](../Sources/MilixApp/AppDelegate.swift) читает [CommandLineParams](../Sources/MilixCore/App/CommandLineParams.swift).
2. [SingleInstanceCoordinator](../Sources/MilixCore/App/SingleInstanceCoordinator.swift) определяет владельца группы. Следующий вызов в той же группе передаёт ему команду. `--group` изолирует экземпляры для отладки.
3. `AppDelegate.handleLaunch` обрабатывает запуск CLI, открытие файлов и каталоги Finder. [ActionRouter](../Sources/MilixApp/App/ActionRouter.swift) доставляет именованные действия приложения, окна и терминала.
4. [AppWindowController](../Sources/MilixApp/Window/AppWindowController.swift) управляет окном, списком сеансов, боковой панелью, вкладками, меню и закрытием. [QuakeController](../Sources/MilixApp/Window/QuakeController.swift) управляет отдельным окном Quake.

Для нового действия проверьте маршрут из интерфейса и из `--action`, если он поддерживается. Заголовки пользовательских команд локализуются в [ресурсах приложения](../Sources/MilixApp/Resources/Localization/).

## Окно → сеанс → панель → PTY

- [SessionController](../Sources/MilixApp/Session/SessionController.swift) владеет деревом разбиений и терминалами, определяет фокус и пересылает события синхронного ввода. [SplitNode](../Sources/MilixCore/Session/SplitNode.swift) описывает дерево, а [SessionLayoutView](../Sources/MilixApp/Session/SessionLayoutView.swift) вычисляет рамки панелей.
- [TerminalViewController](../Sources/MilixApp/Terminal/TerminalViewController.swift) применяет профиль, запускает оболочку или команду и обрабатывает завершение, в том числе `close`, `restart` и `hold`. [TerminalChromeView](../Sources/MilixApp/Terminal/TerminalChromeView.swift) содержит шапку, поиск, статус и кнопку участия в синхронном вводе.
- [TerminalWidgetEngine](../Sources/MilixApp/Terminal/TerminalWidgetEngine.swift) добавляет AppKit-интерфейс к [TerminalEngineProtocol](../Sources/MilixCore/Terminal/TerminalEngineProtocol.swift). [SwiftTermEngine](../Sources/MilixApp/Terminal/SwiftTermEngine.swift) соединяет движок, рендерер и процесс PTY. Здесь проходят байты, кодировки, escape-последовательности и пересчёт строк и колонок.
- При живом переносе панель или сеанс перемещаются между владельцами с тем же PTY. Открытие документа восстанавливает раскладку и запускает процессы заново.

### Связанные сценарии

- **Боковая панель и миниатюры.** [SidebarViewController](../Sources/MilixApp/Window/SidebarViewController.swift) показывает переключатель поверх терминала. Таймер окна объединяет обновления миниатюр. `SessionController.captureThumbnail` использует рендерер SwiftTerm для изображения ячеек.
- **Синхронный ввод.** Режим включается на уровне сеанса. У каждой панели есть отдельный флаг участия. Отправка начинается в `TerminalViewController.broadcast`, фильтрация получателей проходит в сеансе и при получении. Копии ввода отправляются в PTY напрямую, чтобы событие не разошлось по кругу.
- **Перетаскивание.** Когда вкладка покидает полосу, [LiveSessionDragWindow](../Sources/MilixApp/Session/LiveSessionDragWindow.swift) временно размещает представление живого сеанса в окне под указателем. Milix определяет цель по результату системного hit test. [SessionDragCoordinator](../Sources/MilixApp/Session/SessionDragCoordinator.swift) и [SessionDragPreview](../Sources/MilixApp/Session/SessionDragPreview.swift) обеспечивают данные и снимок для других жестов переноса. Проверьте владельца объекта и фокус после завершения или отмены.
- **Настройки и тема.** [AppSettings](../Sources/MilixCore/Settings/AppSettings.swift) и [KeybindingsStore](../Sources/MilixCore/Settings/KeybindingsStore.swift) используют UserDefaults. [ProfileStore](../Sources/MilixCore/Settings/ProfileStore.swift) хранит профили в Application Support. Терминал разрешает системные цвета в теме своего окна, явные цвета профиля задаются отдельно.
- **Файлы.** [SessionFileService](../Sources/MilixCore/Session/SessionFileService.swift) обслуживает открытие, сохранение и недавние файлы. [SessionSerializer](../Sources/MilixCore/Session/SessionSerializer.swift) кодирует JSON `.tilix`. Пример прежнего формата находится в [Tests/Fixtures](../Tests/Fixtures/).

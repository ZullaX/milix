# M04 — соответствие Linux и macOS

Имена Linux относятся к `terminal.d`, кроме строк с явным именем файла.
Состояние и действия панели принадлежат `TerminalViewController`. Платформенные
операции над эмулятором выполняет `SwiftTermEngine`.

| Linux | macOS | Статус |
| --- | --- | --- |
| `Terminal.this` | `TerminalViewController.init` | Готово |
| `createUI` | `loadView`, `TerminalChromeView.init` | Готово |
| `createTitlePane` | Заголовок, меню, индикатор bell и кнопка закрытия | Готово |
| `createVTE` | `SwiftTermEngine.ProcessView` | Готово |
| `createActions` | `TerminalAction`, `perform` | Готово для M04 |
| `createPopover` | `makeActionsMenu` | Готово |
| `ACTION_COPY` | `copySelectionToPasteboard` | Готово |
| `ACTION_COPY_AS_HTML` | `.copyAsHTML` | M09 |
| `ACTION_PASTE` | `paste`, нативный буфер обмена | Готово |
| `ACTION_PASTE_PRIMARY` | `.pastePrimary`, общий буфер macOS | Готово |
| `ACTION_ADVANCED_PASTE` | `.advancedPaste` | M09 |
| `ACTION_SELECT_ALL` | `selectAll` | Готово |
| `ACTION_UNSELECT_ALL` | `unselectAll` | Готово |
| `zoomIn` | `.zoomIn`, `updateFont` | Готово |
| `zoomOut` | `.zoomOut`, `updateFont` | Готово |
| `zoomNormal` | `.zoomNormal`, `updateFont` | Готово |
| `ACTION_TITLE_STYLE` | `.titleStyle`, настройка `terminalTitleStyle` | Готово |
| `ACTION_LAYOUT` | `editOverrides` | Готово |
| `ACTION_MAXIMIZE` | `terminalRequestMaximize` | Переключение панелей в M05 |
| `ACTION_CLOSE` | `requestClose`, `terminalRequestClose` | Готово. Определение foreground-процесса для подтверждения ещё открыто. |
| `ACTION_READ_ONLY` | `isReadOnly`, блокировка ввода и вставки | Готово |
| `ACTION_RESET` | `reset(clear: false)`, DECSTR | Готово |
| `ACTION_RESET_AND_CLEAR` | `reset(clear: true)`, RIS | Готово |
| `ACTION_SCROLL_UP` | `scroll(lines: -1)` | Готово |
| `ACTION_SCROLL_DOWN` | `scroll(lines: 1)` | Готово |
| `ACTION_PAGE_UP` | `scrollPage(up: true)` | Готово |
| `ACTION_PAGE_DOWN` | `scrollPage(up: false)` | Готово |
| `ACTION_TOGGLE_MARGIN` | `setMargin` | Готово. Позиция рассчитывается по метрике шрифта. |
| `ACTION_FIND*` | Терминальный движок, заглушки действий | Интерфейс в M09 |
| `ACTION_MONITOR_SILENCE` | `.monitorSilence` | M09 |
| `ACTION_SYNC_INPUT_OVERRIDE` | Поле переопределения и делегат ввода | M10 |
| `updateTitle` | `updateTitle`, `terminalDidChangeTitle` | Готово |
| `replaceVariables` | `TitleFormatter.expand` | Готово. `iconTitle` использует заголовок движка. |
| `updateTitleBar` | `updateHeader` | Готово |
| `updateBadge` | `setBadge` | Базовый шаблон. Оформление и выбор угла остаются открытыми. |
| `checkAutomaticProfileSwitch` | `updateAutomaticProfile`, `findProfileID` | Подключён вызов. Правила в M12. |
| `onProfileDeleted` | Наблюдение `ProfileStore.didChange` и профиль по умолчанию | Готово |
| Применение GSettings профиля | `applyProfile`, `configureDisplay` | Шрифт, цвета, курсор, прокрутка, полоса прокрутки, bold-is-bright |
| Профиль VTE: encoding, allow-bold, cell width/height | Адаптер SwiftTerm | UTF-8. Меню кодировок, отключение начертания bold и масштаб ячеек остаются открытыми. |
| `spawnTerminalProcess` | `launch`, `TerminalCommand.resolve` | Рабочий каталог, пользовательская команда, login shell, переменные терминала. Системный прокси macOS не импортируется. |
| `onTerminalChildExited` | `processExited`, `relaunch` | Close, restart, hold. Коды выхода нормализованы из wait status. |
| Сигнал bell | `ringBell` | Нет, звук, значок, звук и значок |
| `focusTerminal` | AppKit first responder, `focusFollowMouse` | Готово |
| Dim inactive | `updateFocus`, `setDimOpacity` | Готово |
| Прозрачность фона | `updateTransparency`, `setBackgroundOpacity` | Готово |
| `isPasteUnsafe` | Подтверждение многострочной вставки | Базовый режим M04 |
| `serialize` / `deserialize` | `snapshot`, `TerminalState`, Codable | Готово |
| `session.d: serializeTerminal` | JSON терминального узла | Готово. Дерево сессии в M05. |

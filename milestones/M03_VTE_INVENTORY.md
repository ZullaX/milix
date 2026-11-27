# M03 — вызовы VTE в оригинальном Tilix

Номера строк относятся к `tilix/source/gx/tilix/terminal/`. Список охватывает прямые вызовы через `vte.`. Вызовы виджета GTK включены для последующего распределения между движком и AppKit.

## PTY и процессы

- `addOnChildExited` — `terminal.d:907`
- `getChildPid` — `terminal.d:3967`
- `getPty` — `terminal.d:3942`, `terminal.d:3961`, `terminal.d:3980`
- `getUserShell` — `terminal.d:2710`, `terminal.d:2793`
- `ptyNewSync` — `terminal.d:2830`
- `setPty` — `terminal.d:2892`
- `spawnSync` — `terminal.d:2896`

## Ввод и вывод

- `addOnCommit` — `terminal.d:1075`
- `addOnContentsChanged` — `terminal.d:952`, `terminal.d:1008`
- `addOnTextDeleted` — `terminal.d:1090`
- `feedChild` — `terminal.d:720`, `terminal.d:1038`, `terminal.d:1392`, `terminal.d:1733`, `terminal.d:1745`, `terminal.d:2628`, `terminal.d:3416`, `terminal.d:3424`
- `getEncoding` — `terminal.d:474`
- `getInputEnabled` — `terminal.d:1317`, `terminal.d:4080`, `terminal.d:4098`
- `getTextRange` — `terminal.d:988`, `terminal.d:1641`
- `reset` — `terminal.d:670`, `terminal.d:677`, `terminal.d:4040`, `terminal.d:4043`
- `setEncoding` — `terminal.d:760`, `terminal.d:2347`
- `setInputEnabled` — `terminal.d:649`, `terminal.d:4096`
- `writeContentsSync` — `terminal.d:3697`

## Цвета, шрифты и курсор

- `getColorBackgroundForDraw` — `terminal.d:3488`
- `getCursorPosition` — `terminal.d:966`, `terminal.d:985`, `terminal.d:1049`, `terminal.d:1621`
- `getFont` — `terminal.d:3469`
- `getFontScale` — `terminal.d:3731`, `terminal.d:3732`, `terminal.d:3737`, `terminal.d:3738`
- `matchSetCursorType` — `terminal.d:2570`, `terminal.d:2609`
- `setAllowBold` — `terminal.d:2240`
- `setBoldIsBright` — `terminal.d:2444`
- `setCellHeightScale` — `terminal.d:2449`
- `setCellWidthScale` — `terminal.d:2454`
- `setCjkAmbiguousWidth` — `terminal.d:2350`
- `setClearBackground` — `terminal.d:3189`
- `setColorBold` — `terminal.d:2200`, `terminal.d:2202`
- `setColorCursor` — `terminal.d:2311`, `terminal.d:2314`
- `setColorCursorForeground` — `terminal.d:2310`, `terminal.d:2313`
- `setColorHighlight` — `terminal.d:2300`, `terminal.d:2303`
- `setColorHighlightForeground` — `terminal.d:2299`, `terminal.d:2302`
- `setColors` — `terminal.d:2214`, `terminal.d:2219`
- `setCursorBlinkMode` — `terminal.d:2353`
- `setCursorShape` — `terminal.d:2246`
- `setDisableBGDraw` — `terminal.d:1181`
- `setFont` — `terminal.d:2368`
- `setFontScale` — `terminal.d:3732`, `terminal.d:3738`, `terminal.d:3743`
- `setTextBlinkMode` — `terminal.d:2439`

## Прокрутка

- `addOnScroll` — `terminal.d:2421`
- `getVadjustment` — `terminal.d:775`, `terminal.d:780`, `terminal.d:785`, `terminal.d:790`, `terminal.d:1144`, `terminal.d:1547`, `terminal.d:1582`, `terminal.d:1583`
- `setRewrapOnResize` — `terminal.d:2243`
- `setScrollOnKeystroke` — `terminal.d:2334`
- `setScrollOnOutput` — `terminal.d:2331`
- `setScrollbackLines` — `terminal.d:2338`

## Поиск

- `searchFindNext` — `terminal.d:503`, `terminal.d:507`
- `searchFindPrevious` — `terminal.d:501`, `terminal.d:509`
- `searchSetRegex` — `search.d:225`, `search.d:240`
- `searchSetWrapAround` — `search.d:196`, `terminal.d:902`

## Выделение и буфер обмена

- `addOnSelectionChanged` — `terminal.d:1066`
- `copyClipboard` — `terminal.d:516`, `terminal.d:1070`
- `copyClipboardFormat` — `terminal.d:522`
- `getHasSelection` — `terminal.d:515`, `terminal.d:521`, `terminal.d:1036`, `terminal.d:1069`, `terminal.d:1986`, `terminal.d:1988`
- `pasteClipboard` — `terminal.d:1495`
- `pastePrimary` — `terminal.d:1497`
- `pasteText` — `terminal.d:1450`, `terminal.d:1491`, `terminal.d:1493`
- `selectAll` — `terminal.d:577`
- `unselectAll` — `terminal.d:578`

## Ссылки и шаблоны

- `hyperlinkCheckEvent` — `terminal.d:1879`
- `matchAddRegex` — `terminal.d:2568`, `terminal.d:2607`
- `matchCheckEvent` — `terminal.d:1929`
- `matchRemove` — `terminal.d:2586`
- `matchRemoveAll` — `terminal.d:2562`
- `setAllowHyperlink` — `terminal.d:904`

## Сигналы и метаданные

- `addOnBell` — `terminal.d:908`
- `addOnCurrentDirectoryUriChanged` — `terminal.d:932`
- `addOnCurrentFileUriChanged` — `terminal.d:944`
- `addOnIconTitleChanged` — `terminal.d:927`
- `addOnNotificationReceived` — `terminal.d:947`
- `addOnTerminalScreenChanged` — `terminal.d:1009`
- `addOnWindowTitleChanged` — `terminal.d:920`
- `getCurrentDirectoryUri` — `terminal.d:2652`
- `getIconTitle` — `terminal.d:1311`
- `getWindowTitle` — `terminal.d:1307`
- `setAudibleBell` — `terminal.d:2237`

## Размеры

- `addOnSizeAllocate` — `terminal.d:1012`
- `getCharWidth` — `terminal.d:3509`, `terminal.d:3510`
- `getColumnCount` — `terminal.d:1313`
- `getRowCount` — `terminal.d:1314`
- `setHexpand` — `terminal.d:899`
- `setSize` — `terminal.d:3833`
- `setVexpand` — `terminal.d:900`

## События и свойства виджета

- `addOnButtonPress` — `terminal.d:1024`
- `addOnDragDataReceived` — `terminal.d:3184`
- `addOnDragLeave` — `terminal.d:3186`
- `addOnDragMotion` — `terminal.d:3185`
- `addOnDraw` — `terminal.d:3193`, `terminal.d:3195`
- `addOnEnterNotify` — `terminal.d:1015`
- `addOnFocusIn` — `terminal.d:945`
- `addOnFocusOut` — `terminal.d:946`
- `addOnKeyPress` — `terminal.d:1044`
- `addOnKeyRelease` — `terminal.d:1025`
- `addOnPopupMenu` — `terminal.d:1114`
- `dragDestSet` — `terminal.d:3174`
- `event` — `terminal.d:4037`
- `getMapped` — `terminal.d:913`
- `getPangoContext` — `terminal.d:3540`
- `getParent` — `terminal.d:3879`
- `getStyleContext` — `terminal.d:2251`, `terminal.d:2252`, `terminal.d:3619`, `terminal.d:3620`
- `getWindow` — `terminal.d:1727`, `terminal.d:1728`
- `grabFocus` — `search.d:111`, `search.d:160`, `terminal.d:444`, `terminal.d:1019`, `terminal.d:1399`, `terminal.d:2787`, `terminal.d:3925`
- `isFocus` — `terminal.d:3606`
- `onButtonPressEvent` — `terminal.d:1963`
- `queueDraw` — `terminal.d:796`, `terminal.d:814`, `terminal.d:817`, `terminal.d:1100`, `terminal.d:1103`, `terminal.d:1266`, `terminal.d:2460`, `terminal.d:3332`, `terminal.d:3342`, `terminal.d:3475`
- `setBackspaceBinding` — `terminal.d:2341`
- `setDeleteBinding` — `terminal.d:2344`
- `setMouseAutohide` — `terminal.d:2372`
- `setWordCharExceptions` — `terminal.d:2435`

## Обёртки и проверки возможностей

- `gx/gtk/vte.d` — проверка версии VTE, доступных сигналов и символов библиотеки.
- `gx/tilix/terminal/exvte.d` — дополнительные сигналы уведомлений и смены экрана, динамическое подключение функций отрисовки фона.
- `gx/tilix/terminal/regex.d` — создание регулярных выражений для поиска и распознавания ссылок.

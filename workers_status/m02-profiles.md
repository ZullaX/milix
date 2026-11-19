# M02 — Profile и ProfileStore (порт модели профилей)

STATUS: DONE

ROLE: worker

FILES:
- tilix_for_mac/Sources/MilixCore/Settings/Profile.swift
- tilix_for_mac/Sources/MilixCore/Settings/ProfileStore.swift
- tilix_for_mac/Tests/MilixTests/ProfileStoreTests.swift

DONE:
- Создан `Profile` — struct, Codable, Equatable, Identifiable со всеми 53 ключами gschema `com.gexperts.Tilix.Profile` (включая inherited `list` и `default` из SettingsList). Все 51 профильный ключ: visible-name, shortcut, default-size-columns, default-size-rows, cell-height-scale, cell-width-scale, cursor-blink-mode, cursor-shape, text-blink-mode, terminal-bell, allow-bold, bold-is-bright, rewrap-on-resize, use-system-font, font, draw-margin, background-transparency-percent, dim-transparency-percent, foreground-color, background-color, cursor-colors-set, cursor-background-color, cursor-foreground-color, highlight-colors-set, highlight-background-color, highlight-foreground-color, palette, use-theme-colors, show-scrollbar, scrollback-lines, scrollback-unlimited, scroll-on-keystroke, scroll-on-output, backspace-binding, delete-binding, cjk-utf8-ambiguous-width, terminal-title, select-by-word-chars, exit-action, login-shell, use-custom-command, custom-command, encoding, automatic-switch, custom-hyperlinks, triggers, badge-text, badge-color, badge-color-set, badge-position, badge-use-system-font, badge-font, notify-silence-enabled, notify-silence-threshold, bold-color, bold-color-set.
- Defaults совпадают с `<default>` в gschema XML: name="Default", shortcut="disabled", defaultSizeColumns=80, defaultSizeRows=24, cursorBlinkMode=.system, cursorShape=.block, terminalBell=.sound, allowBold=true, boldIsBright=true, rewrapOnResize=true, useSystemFont=true, font="Monospace 12", drawMargin=80, foregroundColor="#00FF00", backgroundColor="#000000", palette 16 цветов #RRGGBB, scrollbackLines=8192, scrollOnKeystroke=true, backspaceBinding=.asciiDelete, deleteBinding=.deleteSequence, encoding="UTF-8", badgePosition=.northeast, badgeFont="Monospace 12", и т.д.
- CodingKeys с raw = snake_case названия из gschema для корректной JSON-сериализации. Добавлен `case id` (raw="id", JSON-ключ "id") первым кейсом, с комментарием `// Identity`, в порядке полей struct. Это исправляет ошибку компиляции: `type 'Profile' does not conform to protocol 'Decodable'` — авто-синтез Codable не мог найти matching CodingKey для stored-свойства `var id: String`.
- `static func defaultProfile()` с id = UUID().uuidString.
- Создан `ProfileStore` — порт ProfileManager из preferences.d (prfMgr). Методы: allProfileIDs(), profile(id:), profile(forID:), createProfile(name:), deleteProfile(id:), defaultProfileID get/set, duplicateProfile(id:), findProfileID(username:hostname:directory:) → nil stub (M12).
- Персистенция: JSON файлы в `Paths.profilesDir/<uuid>.json` + индекс `profiles/index.json` с форматом `{"list":["uuid",...],"default":"uuid"}`.
- Первый запуск: если index пуст — создаётся Default профиль с UUID.
- Все операции через `PathConfiguration.current.applicationSupport` — в тестах подменяется на temp.
- Создан `ProfileStoreTests` с 15 тестами: first run default, createProfile (add to list, write file, default values check), profile retrieval, duplicateProfile (new id, same fields), deleteProfile (remove from index, remove file, update default), defaultProfileID get/set persistence, round-trip recreation, stub findProfileID, verification that writes go to temp not real Application Support.

LEFT:
- Нет.

FACTS:
- Все enum-типы (ThemeVariant, CursorBlinkMode, CursorShape, BellMode, TextBlinkMode, EraseBinding, ExitAction, Quadrant, CjkWidth, TerminalTitle) уже определены в SettingsKeys.swift — используются напрямую.
- ProfileKey enum содержит 53 case: 2 inherited (list, default) + 51 profile-specific.
- Paths.profilesDir возвращает URL из PathConfiguration.current.applicationSupport/profiles.
- PathConfiguration.current можно подменять в тестах на temp-каталог.
- JSON-сериализация использует стандартный Codable с CodingKeys mapping camelCase → snake_case gschema keys.
- Формат palette в JSON — массив из 16 строк #RRGGBB (без альфа-канала).

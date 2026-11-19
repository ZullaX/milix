# KeybindingsStore M02
STATUS: DONE
ROLE: worker-implement
FILES: tilix_for_mac/Sources/MilixCore/Settings/KeybindingsStore.swift
DONE: 
- Создан/исправлен файл KeybindingsStore.swift
- Исправлены 65 ссылок на enum: `AppSettingKey` → `KeybindingKey` (это был критический баг — старый файл использовал enum App Settings вместо Keybindings)
- Исправлены 9 defaults, не совпадавших с gschema XML:
  - terminal-close: "disabled" → "<Shift><Ctrl>W"
  - terminal-maximize: "disabled" → "<Shift><Ctrl>X"
  - terminal-select-bookmark: "disabled" → "<Ctrl><Shift>b"
  - terminal-scroll-up: "disabled" → "<Ctrl><Shift>Up"
  - terminal-scroll-down: "disabled" → "<Ctrl><Shift>Down"
  - terminal-page-up: "Page_Up" → "<Shift>Page_Up"
  - terminal-page-down: "Page_Down" → "<Shift>Page_Down"
  - terminal-toggle-margin: "disabled" → "<Ctrl><Alt>m"
  - nautilus-open: "disabled" → "<Ctrl><Alt>t"
- Все 65 KeybindingKey cases покрыты defaults
- Round-trip: save → JSON serialization → load
- resetToDefaults() восстанавливает defaults
- Только Foundation, без AppKit
- Поддержка инъекции defaults через init(suiteName:) для тестов
LEFT: 
- Конвертация GTK-акселераторов в NSEvent (M07)
- Подписки на изменения настроек
- Интеграция с UI (NSEvent, Menu)
FACTS: 
- KeybindingKey enum: 65 cases в SettingsKeys.swift
- applicationID = "com.gexperts.Tilix" (Constants.swift)
- gschema defaults из com.gexperts.Tilix.Keybindings (schema XML lines 938-1286)
- Тип всех ключей в gschema: 's' (string)
- "disabled" — валидное значение GTK-акселератора (отключено)

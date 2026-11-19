# M02 — AppSettings (фасад глобальных настроек)
STATUS: DONE
ROLE: worker-implement
FILES: tilix_for_mac/Sources/MilixCore/Settings/AppSettings.swift
DONE: Файл AppSettings.swift уже существовал и содержал полный каркас. Исправлены 3 несоответствия спецификации:
  1. Notification.Name("tilixSettingsChanged") — было "com.gexperts.Tilix.settingsChanged"
  2. init(defaults: UserDefaults? = nil) — было private init(suiteName: String? = ...)
  3. Fallback при nil → UserDefaults(suiteName: Constants.applicationID)! — было .standard

Полный аудит существующего файла:
  — final class AppSettings + static let shared = AppSettings() ✓
  — 56 свойств по всем AppSettingKey cases (Bool/Int/Double/String/[String]/enum) ✓
  — registerDefaults() с 56 значениями из gschema com.gexperts.Tilix.Settings (строки 159–528) ✓
  — changePublisher через NotificationCenter.publisher(.tilixSettingsChanged) ✓
  — notify(_:) постит NotificationCenter.default.post(name:.tilixSettingsChanged, userInfo:["key":…]) ✓
  — Только Foundation + os, без AppKit ✓

LEFT: Нет. Все 56 AppSettingKey покрыты типизированными свойствами и registerDefaults.
FACTS: 
- Constants.applicationID = "com.gexperts.Tilix" (tilix_for_mac/Sources/MilixCore/Constants.swift, L7)
- 56 кейсов AppSettingKey: SettingsKeys.swift L141-209
- Все enum types (ThemeVariant, BackgroundImageMode, … QuakePosition) — SettingsKeys.swift L9-135
- Defaults gschema: lines 159-528 секции schema id="com.gexperts.Tilix.Settings"
- SЕКЦИИ PROFILE (784-919) и KEYBINDINGS (938-1281) НЕ используются в AppSettings
- Путь Resources в Package.swift: .copy("Resources/schemes")

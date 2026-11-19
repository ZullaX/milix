# M02 Fix Profile Codable conformance
STATUS: DONE
ROLE: worker-implement
FILES: tilix_for_mac/Sources/MilixCore/Settings/SettingsKeys.swift
DONE: Added Codable conformance to 8 enum types used by Profile struct: BellMode, CursorBlinkMode, CursorShape, TextBlinkMode, CjkWidth, EraseBinding, ExitAction, Quadrant. All enums previously declared as `String, CaseIterable` now declare as `String, CaseIterable, Codable`. Swift auto-synthesizes Codable for RawRepresentable enums with String raw values, so no additional coding keys or methods needed. Enum case names and raw values unchanged (they match gschema key strings).
LEFT: none
FACTS: Profile struct (Profile.swift) declares `Codable, Equatable, Identifiable`. Its 8 enum-typed properties (cursorBlinkMode: CursorBlinkMode, cursorShape: CursorShape, textBlinkMode: TextBlinkMode, terminalBell: BellMode, backspaceBinding: EraseBinding, deleteBinding: EraseBinding, cjkUtf8AmbiguousWidth: CjkWidth, exitAction: ExitAction, badgePosition: Quadrant) require their types to conform to Codable. Swift synthesizes Codable for `enum T: String` automatically. Other enums in SettingsKeys.swift (ThemeVariant, BackgroundImageMode, BackgroundImageScale, NewInstanceMode, TerminalTitle, Alignment, WindowStyle, Position, QuakePosition, AppSettingKey, ProfileKey, KeybindingKey) are NOT used by Profile and were not modified.

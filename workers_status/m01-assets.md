# M02 — Fix compilation errors in KeybindingsStore.swift

STATUS: DONE
ROLE: worker-implement
FILES: tilix_for_mac/Sources/MilixCore/Settings/KeybindingsStore.swift
DONE: Исправлены все 3 ошибки компиляции в KeybindingsStore.swift:
  1. Строка 26: убран оператор `?? "unknown"` — `Constants.applicationID` это `static let` типа `String`, не `String?`. Оператор `??` неприменим к не-optional типу. Значение `Constants.applicationID` всегда определено.
  2. Строка 40: `setShortcut` помечен `mutating` — метод присваивает `bindings[key] = value`, но `KeybindingsStore` — struct, мутация var-свойств требует `mutating`.
  3. Строка 46: `resetToDefaults` помечен `mutating` — метод присваивает `bindings = Self.defaultsForAllKeys()`, то же ограничение struct.
  Семантика сохранена: публичные имена методов, их сигнатуры (кроме добавления `mutating`) и default-значения не изменены.
LEFT: нет
FACTS: Constants.applicationID определяется в `tilix_for_mac/Sources/MilixCore/Constants/Constants.swift` как `static let applicationID = "com.gexperts.Tilix"` — plain `String`, не optional. `KeybindingsStore` — `struct` с `private var bindings: [String: String]`.

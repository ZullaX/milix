# задача
Починить ошибку компиляции в Swift-пакете порта Tilix (веха M02): `cannot convert value of type 'Range<String.Index>' to expected argument type 'NSRange'` в `TitleFormatter.swift:31`.

STATUS: DONE
ROLE: worker
FILES: tilix_for_mac/Sources/MilixCore/Settings/TitleFormatter.swift
DONE: Исправлена конверсия Range<String.Index> → NSRange в вызове regex.matches(in:options:range:) на строке 31. Конверсия выполнена через NSRange(range, in: string), как уже используется на строке 45 для replaceCharacters. Логика форматирования и сигнатуры методов не изменены.
LEFT: нет
FACTS: Ошибка была вызвана передачей Swift Range<String.Index> в NSRegularExpression.matches, который ожидает NSRange. Правильный паттерн конверсии: NSRange(range, in: string).

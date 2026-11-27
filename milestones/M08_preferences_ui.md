# M08 — Preferences UI + Profile editor

**Статус:** Реализовано, на проверке интерфейса
**Зависимости:** M02, M07  
**Цель:** порт `prefeditor/prefdialog.d` + `profileeditor.d` (+ advdialog/titleeditor/common по необходимости) — полноценное окно настроек, редактирование всех Settings/Keybindings/Profiles/Schemes.

---

## 1. Прочитать

| Путь | Фокус |
|---|---|
| `../tilix/source/gx/tilix/prefeditor/prefdialog.d` | структура вкладок Preferences |
| `../tilix/source/gx/tilix/prefeditor/profileeditor.d` | вкладки профиля |
| `../tilix/source/gx/tilix/prefeditor/advdialog.d` | advanced dialogs |
| `../tilix/source/gx/tilix/prefeditor/titleeditor.d` | title editor helpers |
| `../tilix/source/gx/tilix/prefeditor/bookmarkeditor.d` | только если bookmarks prefs здесь; иначе M09 |
| gschema defaults | валидация контролов |

---

## 2. Target

```
Sources/MilixApp/Preferences/
  PreferencesWindowController.swift
  GlobalPreferencesViewController.swift
  AppearancePreferencesViewController.swift
  QuakePreferencesViewController.swift
  KeybindingsPreferencesViewController.swift
  ProfileListViewController.swift
  ProfileEditorViewController.swift
  ColorSchemePickerViewController.swift
```

UI: AppKit (`NSTabViewController` / `NSSplitView`) **или** SwiftUI обёртка в `NSHostingController`. Допустимо SwiftUI **только** в этом модуле.

---

## 3. Структура окна Preferences (must вкладки)

Сопоставить с Tilix:

1. **Global / Behavior** — prompts, new-instance-mode, tabs, sidebar, paste options, search defaults, focus-follow-mouse, copy-on-select, process-monitor, transparency enable, background image, …
2. **Appearance** — theme-variant, window-style, terminal title style, wide handle, overlay scrollbar, app-title template
3. **Quake** — все `quake-*` ключи
4. **Keybindings** — таблица action → recorder shortcut → save в KeybindingsStore; Reset defaults
5. **Profiles** — список слева + editor справа
6. **Advanced** (optional tab) — encodings list, custom hyperlinks global, triggers global, proxy env

Каждый контрол **двусторонне** связан с `AppSettings` / stores. Изменения применяются live к открытым терминалам через notifications (уже из M02/M04).

---

## 4. Profile editor tabs (must)

Порт секций `profileeditor.d`:

1. **Text** — font, allow bold, blink, cell scale, margin  
2. **Colors** — scheme picker, palette 16, fg/bg, cursor/highlight/bold colors, transparency, dim  
3. **Scrolling** — scrollback, scroll on output/keystroke, scrollbar  
4. **Command** — login shell, custom command, exit action  
5. **Badge** — text, color, position, font (даже если render в M12 — settings must)  
6. **Advanced** — bell, encoding, backspace/delete binding, select-by-word-chars, automatic-switch list, hyperlinks, triggers, notify-silence  

Кнопки профиля: Add, Duplicate, Delete (с `prompt-on-delete-profile`), Set Default, Rename.

Color scheme apply: выбрать схему → записать в профиль через `ColorSchemeStore.apply`.

---

## 5. Keybindings editor

- List all action ids + human labels (можно взять из shortcuts.ui / gettext strings).
- Click → capture next key chord → store GTK-format string via reverse converter **или** store Mac-native and keep converter bidirectional.
- Рекомендация: хранить GTK-format для parity с Linux exports.

Unit: round-trip parse/format.

---

## 6. Validation

- Int ranges как в gschema (`quake-height-percent` 10–100 и т.д.).
- Palette всегда 16.
- Не давать удалить последний профиль / default без замены.

---

## 7. Шаги

1. Skeleton Preferences window + open from menu/⌘,.  
2. Global + Appearance bound to AppSettings.  
3. Quake tab.  
4. Profiles list + Colors/Text editors.  
5. Remaining profile tabs.  
6. Keybindings editor.  
7. Manual: изменить цвет профиля → активный терминал обновляется без рестарта.

---

## 8. Acceptance Criteria

- [ ] Все must-вкладки существуют и пишут в stores.
- [ ] Profile CRUD из UI.
- [ ] Scheme apply меняет palette профиля.
- [ ] Keybinding change работает в сессии (перехват ShortcutManager).
- [ ] Live apply цветов/шрифта.
- [ ] Нет регрессии `swift build`.
- [ ] Создан `milestones/M08_PREFS_COVERAGE.md`: список ключей → UI control (или «API only»).

---

## 9. Запрещено

- Переписывать ProfileStore.
- Блокировать M09 из-за идеального pixel-perfect UI — функциональность важнее красоты.


## Реализация и проверка

Окно SwiftUI открывается из меню, по Command+, и из `--preferences`.
Шесть страниц профиля используют общий механизм немедленного сохранения.
Новый цветовой набор применяется вместе с 16 цветами палитры через
`ColorSchemeStore`. ShortcutManager перечитывает настройки после записи.

Прогнано 110 тестов, включая открытие окна, применение схемы,
сохранение и удаление профилей, изменение шрифта в открытом PTY,
переназначение сочетания и двустороннее преобразование формата GTK.
Ручная проверка внешнего вида и взаимодействий доступна в сборке M08.
См. [покрытие настроек](M08_PREFS_COVERAGE.md).

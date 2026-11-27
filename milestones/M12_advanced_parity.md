# M12 — Triggers, badges, auto-profile, i18n, packaging, parity audit

**Статус:** Review — release собран, ручная проверка и остатки паритета в [отчёте](M12_PARITY_REPORT.md)
**Зависимости:** M09, M10, M11  
**Цель:** закрыть оставшиеся фичи parity-матрицы, локализацию, упаковку `.app`, финальный аудит. После этой вехи порт считается **feature-complete** для Must/Should из `PORT_PLAN.md`.

---

## 1. Прочитать

| Путь | Фокус |
|---|---|
| `terminal.d` `onVTECheckTriggers` / `processTrigger` / badge | |
| `preferences.d` `findProfileForState` / automatic-switch | |
| `po/*.po` + `gx/i18n/l10n.d` | |
| `data/pkg/desktop`, icons hicolor | app icon |
| весь `PORT_PLAN.md` §6 parity matrix | чеклист |

---

## 2. Target

```
Sources/MilixCore/Terminal/
  TriggerEngine.swift
  BadgeRendererModel.swift
  AutomaticProfileSwitcher.swift
Sources/MilixApp/Terminal/
  BadgeOverlayView.swift
Resources/
  Localizable.xcstrings          // or en.lproj/Localizable.strings
  AppIcon.icns
scripts/
  build_app.sh                   // assemble .app bundle
milestones/
  M12_PARITY_REPORT.md           // обязательно
```

---

## 3. Triggers (Should → стремиться Must-logic)

Формат строк triggers в settings — **извлечь из D/gschema description** в `M12_TRIGGER_FORMAT.md`.

Движок:

- на screen update / periodic — взять новые строки вывода;
- match regex triggers;
- actions: update profile, run command, send notification, set badge, etc. — как в `processTrigger`.

Если точная эмуляция VTE trigger patch невозможна — реализовать line-based matcher на commit/output stream (достаточно для parity UX).

---

## 4. Badges

- Текст с variables (`TitleFormatter`);
- цвет / позиция (quadrant);
- overlay на terminal view (не ломая hit-testing scroll);
- settings badge-font / use-system-font.

---

## 5. Automatic profile switching

Порт `checkAutomaticProfileSwitch` + `ProfileStore.findProfileID(username:hostname:directory:)`:

- правила `automatic-switch` в профиле (hostname/dir globs — точный синтаксис из D);
- при OSC 7 / directory change — переключить профиль если match (не пересоздавая PTY — только applyProfile).

Unit tests на matching.

---

## 6. i18n

1. Заменить user-visible литералы на `String(localized: "key")`.
2. Импортировать **хотя бы** `en` + `ru` (пользователь говорит по-русски) — можно частично вручную из `po/ru.po` для ключевых строк меню/prefs.
3. Полный импорт всех `.po` = Should (скрипт конвертации gettext → strings).

Не блокировать Done на 40 языках — Must: инфраструктура + en + ru базовые строки UI.

---

## 7. Packaging

Собрать `Tilix.app`:

```
Tilix.app/Contents/
  Info.plist          // CFBundleIdentifier=com.gexperts.Tilix
  MacOS/Tilix
  Resources/…
```

`scripts/build_app.sh`: `swift build -c release` → copy binary → plist → icon → `codesign -s -` adhoc.

Опционально: Homebrew formula черновик = Should.

Finder Services вместо Nautilus: optional «Open in Tilix» — nice-to-have.

---

## 8. Parity audit (обязательный артефакт)

Создать `milestones/M12_PARITY_REPORT.md`:

Для каждой строки §6 `PORT_PLAN.md`:

| # | Feature | Status (Done/Partial/N/A/Missing) | Evidence (files/tests) | Notes |
|---|---|---|---|---|

Правила:

- **Must** не может быть Missing.
- Partial допустим только с описанием gap и issue-ссылкой/TODO.
- N/A только для Nautilus.

Также:

- список `TODO(parity)` по репозиторию (`rg 'TODO\(parity\)'`).
- сравнение количества keybindings defaults vs реализованных actions.
- ручной smoke checklist (30 пунктов) с pass/fail.

---

## 9. Polish checklist

- [ ] About dialog полный  
- [ ] App icon  
- [ ] No critical console spam  
- [ ] Memory: open/close 20 terminals без явного leak (поверхностно)  
- [ ] README: установка, hotkey accessibility, known gaps  
- [ ] Обновить `Constants.applicationVersion`  
- [ ] `_STATUS.md` все M01–M12 Done  

---

## 10. Acceptance Criteria

- [ ] Triggers line matcher работает на тестовом сценарии.
- [ ] Badge виден и обновляется.
- [ ] Auto profile switch меняет цвета при смене directory (смоделировать).
- [ ] `Tilix.app` запускается double-click.
- [ ] `M12_PARITY_REPORT.md` заполнен; все Must = Done или Partial с обоснованием.
- [ ] `rg 'TODO\(parity\)'` список приложен к отчёту.
- [ ] en+ru строки для меню/основных prefs.

---

## 11. Финал для сильной модели (ревью)

Ревьюер проверяет:

1. Parity report честный.
2. Нет секретов в репо.
3. Архитектурные границы (SwiftTerm только в engine).
4. Session JSON round-trip.
5. Quake + tiling + profiles + keybindings демо-сценарий 10 минут.

---

## 12. Запрещено

- Объявлять порт Done без `M12_PARITY_REPORT.md`.
- Удалять Linux `../tilix`.
- Менять scope на «переписать с нуля другой терминал» — это порт Tilix.

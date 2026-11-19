# M10 — Session save/load, DnD rearrange/detach, Sync input

**Статус:** Pending  
**Зависимости:** M05, M06 (M07 для меню Open/Save)  
**Цель:** завершить порт session persistence и манипуляций терминалами: файлы сессий совместимые с Tilix JSON, drag-and-drop между панелями/сессиями/окнами, detach в новое окно, полноценный synchronize input.

---

## 1. Прочитать

| Путь | Фокус |
|---|---|
| `session.d` serialize/parse* / initSession | формат файла |
| `terminal.d` serialize/deserialize + DnD handlers | payload |
| `appwindow.d` detach session / open save handlers | |
| `constants.d` `USE_COMMIT_SYNCHRONIZATION` | поведение sync |

---

## 2. Target

```
Sources/MilixCore/Session/
  SessionSerializer.swift          // добить совместимость
  SessionFileService.swift         // open/save URLs, recent list
Sources/MilixApp/Session/
  SessionDragCoordinator.swift
  TerminalDragPayload.swift
Sources/MilixApp/Window/
  DetachController.swift           // new window with terminal/session
```

---

## 3. Session file format (compatibility)

Корневой JSON (из Linux):

```json
{
  "version": "1.0",
  "name": "…",
  "width": 1200,
  "height": 800,
  "child": { … tree … }
}
```

Узлы:

- type: `Paned` / `Terminal` (точные строки — из `M05_SESSION_JSON.md` / D enums);
- Paned: orientation, ratio, scaled_position, child1, child2;
- Terminal: uuid, profile, directory, overrides, sizes, maximized flag…

**Must:** файлы, сохранённые портом, открываются снова портом.  
**Should:** открыть session file, сохранённый Linux Tilix (если ориентация/типы совпали). Тест: положить fixture `Tests/Fixtures/sample-session.json` экспортированный из D-кода логики (можно синтетический по спецификации).

Recent files: `SETTINGS_RECENT_SESSION_FILES_KEY`.

Menus: Open / Save / Save As → `NSOpenPanel` / `NSSavePanel`.  
CLI `-s` path → load into new/current session per NewInstanceMode.

---

## 4. Sync input (полный)

1. Session flag `synchronizeInput`.  
2. Per-terminal `synchronizeInputOverride`.  
3. Источник события:  
   - если порт `USE_COMMIT_SYNCHRONIZATION == false` (default в constants.d) — синхронизировать keystrokes / raw input;  
   - иначе — onCommit текст.  
4. Не эхоить обратно в sender.  
5. Read-only terminals не принимают sync feed.  
6. Action `terminal-sync-input-override` toggle.

Unit test с mock engines: feed counted.

---

## 5. Drag and Drop

### 5.1 Внутри сессии

- Drag terminal chrome/title → drop на другую панель с квадрантом (`DragQuadrant`: left/right/up/down/center).  
- Center = swap или attach per Tilix behavior — **прочитать** `onTerminalRequestMove` / `DragQuadrant` usage.  
- Обновить SplitNode через session APIs (вынести `moveTerminal(src:dest:quadrant:)`).

### 5.2 Между сессиями / окнами

- Если drop из другой сессии: removeTerminal из source (не закрывая process — **перенос VC**), insert в dest.  
- На Mac: `NSDraggingInfo` + custom UTI `com.gexperts.tilix.terminal-uuid` (+ window id).

### 5.3 Detach

- Drop outside / action detach → новое `AppWindowController` с новой Session из одного terminal (порт `onTerminalRequestDetach`).  
- Если в сессии один терминал — detach whole session to new window.

### 5.4 Visual

- Drag image: snapshot terminal view **или** простой label (constants `USE_PIXBUF_DND=false` → простой вариант OK).

---

## 6. Шаги

1. Добить serializer + fixtures + Open/Save.  
2. Sync input end-to-end.  
3. Intra-session DnD.  
4. Cross-session DnD.  
5. Detach to new window.  
6. Manual matrix в `_STATUS.md`.

---

## 7. Acceptance Criteria

- [ ] Save session → quit → open → layout ratios и число терминалов восстановлены (shells новые — OK; directory restore Should).
- [ ] CLI `-s file.json` загружает layout.
- [ ] Sync input: набор в A появляется в B.
- [ ] DnD split quadrant меняет дерево.
- [ ] Detach создаёт новое окно без краша; process продолжает жить (перенос PTY view — если невозможно без reconnect, зафиксировать limitation явно в STATUS; стремиться переносить NSView/engine).
- [ ] Recent session files обновляются.

---

## 8. Риски PTY move

Перенос живого PTY между окнами на AppKit обычно возможен, если переносится один и тот же `TerminalViewController`/`engine` instance. **Не** убивать process при detach. Если SwiftTerm не переживает reparent — баг приоритета P0.

---

## 9. Запрещено

- Менять формат ключей JSON без version bump и миграции.
- Реализовывать Quake hotkey здесь.

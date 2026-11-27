# M05 — Session + SplitNode (tiling engine)

**Статус:** Done
**Зависимости:** M04  
**Цель:** порт `session.d` — дерево тайлов, split H/V, add/remove, resize ratios, focus navigation, maximize, close last→session close. Serialize **дерева** (без файлового UI save/load — M10, но API serialize/deserialize готов).

---

## 0. Ключевое архитектурное решение

Source of truth — **дерево**:

```swift
indirect enum SplitNode: Equatable {
    case leaf(terminalUUID: String)
    case branch(orientation: SplitOrientation, ratio: Double, first: SplitNode, second: SplitNode)
}
enum SplitOrientation { case horizontal, vertical } // horizontal = left|right (GTK Orientation)
```

`SessionController` хранит `root: SplitNode` + `terminals: [String: TerminalViewController]`.  
View строится рекурсивно (`SessionLayoutView`). Не использовать вложенные NSSplitView как модель — только как optional view helper.

Совместимость с GTK: в Tilix `Orientation.HORIZONTAL` = деление налево/направо (терминалы слева-справа). Зафиксировать в комментариях и тестах.

---

## 1. Прочитать

| Путь | Фокус |
|---|---|
| `../tilix/source/gx/tilix/session.d` | `createTerminal`, `addNewTerminal`, `insertTerminal`, `unparentTerminal`, `removeTerminal`, `redistributePanes`, `serialize*`, `parse*`, focus switch, maximize |
| JSON keys: `NODE_TYPE`, `NODE_CHILD`, `NODE_ORIENTATION`, `NODE_RATIO`, `NODE_SCALED_POSITION` | точные строки ключей |

Выписать ключи сериализации в `milestones/M05_SESSION_JSON.md`.

---

## 2. Target

```
Sources/MilixCore/Session/
  SplitNode.swift
  SessionDocument.swift          // Codable tree + meta (name, uuid, width, height)
  SessionSerializer.swift
Sources/MilixApp/Session/
  SessionController.swift        // порт class Session
  SessionLayoutView.swift        // renders SplitNode
  SessionSplitHandleView.swift   // drag resize → updates ratio
Tests/MilixTests/
  SplitNodeTests.swift
  SessionSerializerTests.swift
```

---

## 3. `SessionController` API (must)

```swift
final class SessionController {
    let uuid: String
    var name: String
    var synchronizeInput: Bool
    private(set) var root: SplitNode
    // terminals map

    init(profileID: String, workingDirectory: String?)
    init(from document: SessionDocument) throws

    func addTerminal(relativeTo refUUID: String, orientation: SplitOrientation, side: SplitSide)
    func addAuto(relativeTo refUUID: String) // как ACTION_SESSION_ADD_AUTO — по геометрии
    func closeTerminal(uuid: String)
    func maximizeTerminal(uuid: String?)    // nil = restore
    func focus(uuid: String)
    func focusDirection(_ direction: FocusDirection)
    func focusNext()
    func focusPrevious()
    func resize(uuid: String, direction: ResizeDirection, delta: CGFloat)
    func terminalUUIDs() -> [String]
    func activeTerminalUUID: String?

    func serialize() -> SessionDocument
}
```

Delegate в Window:

```swift
protocol SessionDelegate: AnyObject {
    func sessionRequestClose(_ session: SessionController)
    func sessionRequestDetach(...) // stub → M10
    func sessionDidChangeState(...)
}
```

---

## 4. Алгоритмы (портировать точно)

### 4.1 Split

При `add right` к leaf A:

- заменить leaf A на branch(.horizontal, 0.5, leaf(A), leaf(B_new));
- создать новый TerminalViewController с тем же profile (как Linux);
- rebuild layout.

### 4.2 Close

Порт `unparentTerminal` / `removeTerminal`:

- если sibling существует — поднять sibling на место branch;
- если последний терминал — `sessionRequestClose`;
- перенумеровать terminalID (`sequenceTerminalID`).

### 4.3 Resize

Ratio ∈ (0.05…0.95). Drag handle меняет ratio; keyboard resize — ±шаг.

### 4.4 Maximize

Как в Tilix: помнить `maximizedInfo` и временно показывать только один leaf; restore возвращает дерево.

### 4.5 Focus navigation

Geometric: up/down/left/right относительно frame активной панели (нужны frames из layout).  
Также next/previous в порядке обхода дерева.

---

## 5. Layout view

`SessionLayoutView`:

- recursive layout;
- leaf → embed `TerminalViewController.view`;
- branch → два child frames + handle толщиной из `enable-wide-handle`;
- при resize окна — сохранить ratios.

Performance: не пересоздавать Terminal VC при каждом rebuild — **diff** дерево и переиспользовать VC по UUID.

---

## 6. Sync input (каркас)

В M05:

- флаг `synchronizeInput` на сессии;
- при `terminalSyncInput` — рассылать `feed` всем кроме sender **если** sync on и terminal.synchronizeInputOverride;
- полноценные нюансы commit vs keystroke — уточнить в M10 (`USE_COMMIT_SYNCHRONIZATION`).

---

## 7. Тесты (критично)

Без UI:

1. Split horizontal/vertical изменяет дерево ожидаемо.
2. Close middle node поднимает sibling.
3. Close last → flag/callback.
4. Serialize → deserialize → equal tree (UUIDs preserved).
5. Ratio clamp.
6. Maximize/restore.

Использовать mock `TerminalEngine` / fake Terminal VC factory в Core tests — вынести создание terminal в protocol `TerminalFactory`.

---

## 8. Manual UI smoke (App)

Временный host (или уже AppWindow-lite):

- кнопка «Split Right» / «Split Down»;
- закрытие панели;
- drag handle;
- фокус стрелками (если shortcuts ещё нет — кнопки Debug).

---

## 9. Acceptance Criteria

- [x] Дерево сплитов работает визуально (≥3 панели).
- [x] Close корректно схлопывает.
- [x] Maximize/restore.
- [x] `SessionSerializer` round-trip unit tests green.
- [x] `M05_SESSION_JSON.md` с ключами совместимости.
- [x] TerminalFactory позволяет тестировать без PTY.
- [x] Нет tab bar / multi-session (M06).

---

## 10. Запрещено

- Писать полный AppWindow.
- Файловый Open/Save UI (API serialize — да).
- DnD между окнами.

Проверка с реальными PTY покрывает три панели, геометрический фокус,
перетаскивание разделителя, изменение размера, maximize/restore,
синхронизацию ввода и закрытие. Отдельные тесты покрывают фабрику без PTY
и [формат JSON сессии](M05_SESSION_JSON.md).

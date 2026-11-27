# M11 — Quake mode, notifications, process monitor

**Статус:** Реализовано, на проверке интерфейса
**Зависимости:** M06, M07  
**Цель:** порт drop-down (Quake) терминала и системы уведомлений о завершении процессов / silence monitor.

---

## 1. Прочитать

| Путь | Фокус |
|---|---|
| `appwindow.d` | `_quake`, sizing, hide on focus lose, headerbar hide |
| `application.d` | quake CLI / toggle existing quake window |
| `terminal/monitor.d` | process monitor |
| `terminal/activeprocess.d` | active process name |
| settings `quake-*`, `notify-on-process-complete`, `process-monitor` | |

---

## 2. Target

```
Sources/MilixApp/Window/
  QuakeController.swift
  QuakePanel.swift
Sources/MilixApp/App/
  GlobalHotKey.swift
Sources/MilixCore/Terminal/
  ProcessMonitor.swift
  ActiveProcessTracker.swift
Sources/MilixApp/Platform/
  UserNotificationsGateway.swift
```

---

## 3. Quake mode (Must)

### Поведение Linux → Mac

| Linux | Mac |
|---|---|
| отдельное окно quake | `NSPanel` style / borderless utility window |
| top of screen, width/height % | frame calculation from `NSScreen` |
| alignment left/center/right | origin.x math |
| active monitor / specific monitor | `NSScreen.screens` + mouse location screen |
| hide on lose focus + delay | `NSApp` resign + `DispatchQueue.asyncAfter` |
| keep on top | `.floating` / `window.level = .floating` |
| hide headerbar | toolbar hidden |
| animation disable | `NSAnimationContext` duration 0 |
| show all workspaces | `collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]` |
| toggle by CLI `-q` / second instance | show/hide panel |
| global hotkey | register system hotkey |

### `QuakeController`

```swift
final class QuakeController {
    func toggle()
    func show()
    func hide()
    func applyGeometry(from settings: AppSettings, screen: NSScreen)
    var windowController: AppWindowController // isQuake=true
}
```

Единственный quake window на app (как primary quake в Tilix).

### Global hotkey

- Библиотека `KeyboardShortcuts` **или** Carbon `RegisterEventHotKey`.
- Default: что-то вроде ⌃`` ` `` (control+backtick) — выбрать и сделать настраиваемым в Preferences Quake tab (добавить key `quake-global-hotkey` если в Linux его нет в gschema — **проверить**; иначе использовать отдельный Mac-only setting, не ломая Linux keys).

Accessibility permission: если нужно для global hooks — показать инструкцию в UI при отказе.

---

## 4. Notifications

Порт `notify-on-process-complete`:

- Когда терминал не видим (не active session/terminal) и process завершил команду (Linux VTE patch) — эмулировать:
  - heuristic: prompt returned / child process exit of foreground — use `ActiveProcessTracker` + shell integration if available;
  - fallback: notify on bell + title change patterns = weak;
  - document fidelity gap vs Fedora VTE patches.

Use `UserNotifications` framework (`UNUserNotificationCenter`).  
Sidebar badge / session notification map из `appwindow.d` `sessionNotifications`.

Silence monitor (`terminal-monitor-silence` + profile notify-silence-*): таймер без вывода → notification.

---

## 5. Process monitor

Порт `monitor.d` / `process-monitor` setting:

- отслеживать дочерние процессы PTY (через `sysctl`/libproc или парсинг `ps`);
- показывать имя active process в title variables `${activeProcess}` если есть;
- не блокировать UI — background queue.

---

## 6. Acceptance Criteria

- [ ] Hotkey toggles quake panel.
- [ ] Geometry % width/height/alignment корректны на основном мониторе.
- [ ] Hide on focus loss respects delay setting.
- [ ] Keep on top works.
- [ ] `-q` CLI toggles existing quake.
- [ ] Notification permission request; test notification fires on simulated process-complete API.
- [ ] Process monitor optional: when enabled, active process name updates (manual).
- [ ] Non-quake windows не ломаются.

---

## 7. Запрещено

- Делать quake через обычный NSWindow без floating/panel семантики.
- Требовать VTE patches.


## Реализация и проверка

Quake использует отдельный NSPanel и сохраняет PTY при скрытии. Геометрия,
уровень окна и задержка проверены на встроенном дисплее. Повторный запуск
с параметром `-q` проходит через очередь первичного экземпляра и переключает
текущую панель. Регистрация Carbon и доставка события обработчику проверены
интеграционным тестом. Сочетание по умолчанию — Control + backtick.

Завершение команды определяется по OSC 133, а при отсутствии меток — по
возврату foreground-группы к shell. Очень короткие команды могут завершиться
между выборками. Приложение показывает имя процесса через `${activeProcess}`.
Интеграционный тест проверяет уведомление фонового PTY и однократное
уведомление о тишине через тестовый приёмник. Для проверки системного баннера
используйте Help → Send Test Notification в сборке M11. Доставка баннера
зависит от разрешения macOS.

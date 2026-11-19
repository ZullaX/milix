# Milix для macOS

Полный порт [Tilix](../tilix/) (Linux, D + GTK + VTE) на **Swift + AppKit + SwiftTerm**.

## Документация порта

| Файл | Назначение |
|---|---|
| [PORT_PLAN.md](PORT_PLAN.md) | Главный план: архитектура, правила, parity, список вех |
| [EXECUTOR.md](EXECUTOR.md) | Инструкция для исполняющей (слабой) модели |
| [milestones/](milestones/) | Подробные расписания M01–M12 |
| [MODULE_MAP.md](MODULE_MAP.md) | Карта Linux-файлов → Swift-модули |

Исходный код Linux **не редактировать** — он лежит рядом в `../tilix/` как reference.

## Статус

См. [milestones/_STATUS.md](milestones/_STATUS.md). Сейчас есть только план; код приложения начинается с **M01**.

## Лицензия

MPL-2.0 (как у upstream Tilix).

## Сборка и запуск

```bash
cd tilix_for_mac
swift build
swift test
```

Запуск:

```bash
swift run Milix
```

Или откройте проект в Xcode.

## Исходный код

Linux-исходник (reference, не редактировать) — соседний каталог `../tilix/`.
Подробная карта порта — [PORT_PLAN.md](PORT_PLAN.md).

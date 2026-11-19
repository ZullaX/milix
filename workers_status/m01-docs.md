# M01 — Каркас проекта, конвенции, assets

STATUS: DONE
ROLE: worker-implement
FILES:
- tilix_for_mac/milestones/_STATUS.md
- tilix_for_mac/LICENSE
- tilix_for_mac/CREDITS.md
- tilix_for_mac/README.md

DONE:
- _STATUS.md: M01 → Done (2026-11-19). Notes: «Scaffold готов: SPM Core+App, окно-заглушка, 9 schemes, дым-тест зелёный».
- Build layout заполнен: Targets — MilixCore (library), Tilix (executable), MilixTests;
  Schemes resource path — Sources/MilixApp/Resources/schemes;
  Last swift build — OK 2026-11-19; Last swift test — OK (1 passed, testConstants) 2026-11-19.
- LICENSE — точная копия tilix/LICENSE (MPL-2.0, проверено diff).
- CREDITS.md — Gerald Nunn + контрибьюторы (ссылка на ../tilix/CREDITS.md), SwiftTerm,
  пометка «macOS port: Swift + AppKit + SwiftTerm», лицензия MPL-2.0.
- README.md — порт Tilix на Swift/AppKit/SwiftTerm; сборка swift build / swift run Milix / Xcode;
  ссылка на PORT_PLAN.md; исходник — ../tilix/ (не редактировать).
- swift build exit 0 (чисто); swift test exit 0 (1 passed); swift run — окно открылось.

LEFT: нет

FACTS:
- Layout: Core+App. SPM, платформа .macOS(.v13).
- Сборка полностью успешна: build clean, test 1 passed (testConstants), окно-заглушка работает.
- 9 schemes скопированы как resource.
- SwiftTerm ещё не подключён (M03).
- Linux-исходник tilix/ не троган.

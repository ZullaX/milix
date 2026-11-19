# задача
M02: перенос bundled resources (schemes) в MilixCore

STATUS: DONE

ROLE: worker

FILES:
- tilix_for_mac/Sources/MilixCore/Resources/schemes/
- tilix_for_mac/Package.swift

DONE:
- Перенесён каталог schemes из Sources/MilixApp/Resources/ в Sources/MilixCore/Resources/ (9 JSON-файлов: base16-twilight-dark.json, linux.json, material.json, monokai.json, orchis.json, solarized-dark.json, solarized-light.json, tango.json, yaru.json)
- Package.swift: в таргет MilixCore добавлен resources: [.copy("Resources/schemes")]
- Package.swift: из таргета Tilix удалён .copy("Resources/schemes"), оставлен только .copy("Resources/Icons")
- Проверено: в Sources/MilixApp/Resources/ остался только каталог Icons/
- Paths.swift не менялся — корректен (Bundle.module.resourceURL/schemes)

LEFT:
Нет. Веха M02 по этому куску закрыта.

FACTS:
- Paths.bundledSchemes читает Bundle.module.resourceURL/schemes — Bundle.module относится к таргету MilixCore, поэтому схемы должны быть в ресурсах MilixCore
- Каталог Resources/Icons в MilixApp НЕ трогали
- Сборку/тесты не запускали

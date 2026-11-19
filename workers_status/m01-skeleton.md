# M01 Skeleton

STATUS: DONE
ROLE: worker-implement
FILES: tilix_for_mac/Package.swift, tilix_for_mac/.gitignore, tilix_for_mac/Sources/MilixCore/Constants.swift, tilix_for_mac/Sources/MilixApp/AppDelegate.swift, tilix_for_mac/Tests/MilixTests/SmokeTests.swift
DONE: Все 5 файлов созданы. Package.swift — Swift 5.9, platforms .macOS(.v13), targets: MilixCore (library), Tilix (executable, .copy("Resources/schemes"), .copy("Resources/Icons")), MilixTests (depends ["MilixCore"]). SwiftTerm не подключён. Constants.swift — порт constants.d (applicationID, applicationName, applicationVersion, applicationAuthor, configFolderName, applicationSupportSubpath), без GTK/CSS-констант. AppDelegate.swift — @main, NSWindow 800×600, label-заглушка, activation. SmokeTests.swift — testConstants. .gitignore — SPM/DerivedData patterns.
LEFT: Сборка/запуск (step 9) — это worker-verify. schemes/*.json — создаёт другой агент.
FACTS: Путь ресурсов в Package.swift: .copy("Resources/schemes") относительно Sources/MilixApp/ → Sources/MilixApp/Resources/schemes/. Версия приложения: "1.9.7-macOS.0". Linux source: ../tilix/source/gx/tilix/constants.d (APPLICATION_ID=com.gexperts.Tilix, APPLICATION_NAME=Tilix, APPLICATION_VERSION=1.9.7, APPLICATION_AUTHOR=Gerald Nunn).

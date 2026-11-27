# Сборка и релизы

## Сборка

Для текущего Mac с Xcode и Swift 6:

```bash
./scripts/build_app.sh
./scripts/build_dmg.sh
```

Скрипты принимают новый путь к выходному файлу первым аргументом. По умолчанию результат записывается в `dist/`. `build_app.sh` собирает `.app`, добавляет ресурсы, лицензии и локальную подпись. `build_dmg.sh` добавляет ярлык /Applications, метаданные окна Finder и идентификатор установочного образа.

Если отсутствует Metal Toolchain, установите его через `xcodebuild -downloadComponent MetalToolchain`. Когда установленный SwiftPM поддерживает `--build-system native`, скрипты могут выбрать этот режим автоматически. Для ручного выбора используйте `TILIX_SWIFT_BUILD_SYSTEM=native`. `TILIX_SWIFT_SCRATCH_PATH` задаёт каталог сборки скриптов.

## Проверка образа

```bash
image="dist/Milix-$(uname -m).dmg"
hdiutil verify "$image"
mount_dir=$(mktemp -d)
hdiutil attach -readonly -nobrowse -mountpoint "$mount_dir" "$image"
codesign --verify --deep --strict "$mount_dir/Milix.app"
"$mount_dir/Milix.app/Contents/MacOS/Milix" --version
readlink "$mount_dir/Applications"
hdiutil detach "$mount_dir"
```

Для ручной проверки скопируйте приложение в «Программы» и откройте с подключённым исходным образом. Приложение должно предложить убрать только соответствующий установщик. Проверьте также запуск обычного терминала, ассоциацию `.tilix` и службу Finder **Open in Milix**.

## Публикация

- Обновите версию в [Constants.swift](../Sources/MilixCore/Constants/Constants.swift). Скрипт использует формат `X.Y.Z-macOS.N` для версии и номера сборки.
- Прогоните [тесты GUI и PTY](debugging.md#целевые-прогоны), затем соберите и проверьте артефакт из того же коммита, на который указывает тег.
- Публикуйте `.dmg` и SHA‑256 как файлы GitHub Release. Указывайте архитектуру, минимальную версию macOS и статус подписи. GitHub предоставляет архив исходников, соответствующий тегу.
- Текущие скрипты выполняют локальное подписание. Для обычной установки загруженной сборки без предупреждения Gatekeeper нужен отдельный процесс подписи Developer ID и нотариализации Apple.

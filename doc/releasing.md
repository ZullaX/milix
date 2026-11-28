# Сборка и релизы

## Сборка

Для текущего Mac с Xcode и Swift 6:

```bash
./scripts/build_app.sh
./scripts/build_dmg.sh
```

Скрипты принимают новый путь к выходному файлу первым аргументом. По умолчанию результат записывается в `dist/`. `build_app.sh` собирает `.app`, добавляет ресурсы, лицензии и локальную подпись. `build_dmg.sh` добавляет ярлык /Applications, метаданные окна Finder и идентификатор установочного образа.

Если отсутствует Metal Toolchain, установите его через `xcodebuild -downloadComponent MetalToolchain`. Когда установленный SwiftPM поддерживает `--build-system native`, скрипты могут выбрать этот режим автоматически. Для ручного выбора используйте `TILIX_SWIFT_BUILD_SYSTEM=native`. `TILIX_SWIFT_SCRATCH_PATH` задаёт каталог сборки скриптов.

Для сборки Intel-образа на Apple Silicon задайте архитектуру явно.

```bash
MILIX_BUILD_ARCH=x86_64 ./scripts/build_dmg.sh
```

Допустимые значения `MILIX_BUILD_ARCH` — `arm64` и `x86_64`. Без
переменной скрипты используют архитектуру текущего процесса. Для запуска
Intel-сборки на Apple Silicon нужна Rosetta.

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

[GitHub Actions](../.github/workflows/ci.yml) запускает Swift-тесты на каждый push. Для тегов версий после успешных тестов собираются DMG для Apple Silicon (`arm64`) и Intel (`x86_64`). Для обоих образов проверяются архитектура, версия приложения, подпись, наличие лицензии PCRE2 и совпадение таблицы цветов X.Org и её лицензии с исходными ресурсами. Образы и их SHA‑256 публикуются в одном GitHub Release вместе с архивом исходников по тегу. Теги с суффиксом, например `v0.2.0-rc.1`, создают предварительный релиз. Повторный запуск сохраняет уже опубликованные файлы.

1. Обновите и закоммитьте версию в [Constants.swift](../Sources/MilixCore/Constants/Constants.swift). Для тега `v0.2.0` строка версии приложения должна иметь вид `0.2.0-macOS.N`, где `N` — номер сборки.
2. Прогоните [GUI-тесты](debugging.md#целевые-прогоны) в активной сессии macOS. CI запускает стандартный набор Swift-тестов без GUI и Keychain smoke-тестов, требующих отдельного включения.
3. Отправьте коммит и тег. Проверьте запуск в **Actions** и файлы во вкладке **Releases**.

```bash
git push origin main
git tag -a v0.2.0 -m 'Milix v0.2.0'
git push origin v0.2.0
```

Файл `.dmg` подписан локально. Для установки скачанной сборки без предупреждения Gatekeeper нужен отдельный процесс подписи Developer ID и нотариализации Apple.

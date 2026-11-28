<div align="center">
  <img src="../../Resources/AppIcon.png" alt="Значок Milix" width="104" height="104">
  <h1>Milix</h1>
  <p><a href="../../README.md">English</a></p>
  <p><strong>Терминал для macOS с разбиением на панели</strong></p>
  <p>Вкладки, сеансы, синхронный ввод и профили в одном окне.</p>
  <p><strong><a href="https://github.com/ZullaX/milix/releases/latest/download/Milix-arm64.dmg">Скачать для Apple Silicon</a></strong> · <a href="https://github.com/ZullaX/milix/releases/latest/download/Milix-x86_64.dmg">Скачать для Intel</a> · <a href="https://github.com/ZullaX/milix/releases">Релизы</a></p>
  <p><a href="#установка">Установка</a> · <a href="#возможности">Возможности</a> · <a href="#разработка">Разработка</a></p>
</div>

Milix — независимый аналог [Tilix для Linux](https://github.com/gnunn1/tilix), переписанный для macOS на Swift и AppKit. За эмуляцию терминала отвечает [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm).

## Установка

Milix рассчитан на **macOS 13 и новее**. В [последнем релизе](https://github.com/ZullaX/milix/releases/latest) доступны отдельные DMG для Apple Silicon и Intel. Откройте образ, перетащите Milix в папку **Программы** и запустите установленную копию. Если образ ещё открыт, Milix предложит извлечь его и переместить установщик в Корзину.

Сборка подписана локально и не нотариализирована Apple. Gatekeeper может запросить дополнительное подтверждение или заблокировать запуск на управляемом Mac. [Как macOS проверяет приложения](https://support.apple.com/en-us/102445)

Чтобы получать обновления из приложения, один раз установите Milix v0.2.2 или новее из DMG. Затем откройте **Milix → Проверить обновления…** или включите установку обновлений при выходе.

При первом запуске интерфейс на английском. Выберите русский в **Milix → Preferences → Appearance → Language** и перезапустите приложение.

Для сборки из исходников нужны Xcode и Swift 6:

```bash
git clone https://github.com/ZullaX/milix.git
cd milix
./scripts/build_dmg.sh
```

Готовый образ для архитектуры текущего Mac появится в `dist/`.

## Возможности

- **Панели и вкладки.** Делите окно по горизонтали или вертикали, переносите панели между окнами и переключайтесь между сеансами через вкладки или боковую панель с миниатюрами.
- **Синхронный ввод.** Отправляйте один ввод в несколько панелей сеанса. Кнопка в шапке каждой панели управляет её участием.
- **Профили.** Настраивайте оболочку, шрифт, цвета и прозрачность. Импортируйте и экспортируйте цветовые схемы Tilix в JSON.
- **Сеансы.** Сохраняйте раскладки в `.tilix` и открывайте их из Finder. Файлы сеансов Tilix для Linux можно загрузить через меню **Файл**.
- **Quake и Finder.** Вызывайте выпадающий терминал горячей клавишей и открывайте папки через службу **Open in Milix**.
- **Работа с выводом.** В терминале есть поиск по истории, индивидуальная прокрутка панелей, закладки, расширенная вставка и подстановка паролей из Связки ключей.

## Разработка

```bash
swift run Milix
swift test
```

Чтобы собрать только приложение, запустите `./scripts/build_app.sh`. Готовый пакет появится в `dist/Milix.app`.

Интеграционные тесты AppKit на встроенном дисплее:

```bash
TILIX_RUN_APPKIT_SMOKE=1 TILIX_TEST_DISPLAY=builtin swift test
```


[Документация проекта](../README.md) включает карту архитектуры, сценарии отладки и проверку релиза.

## Лицензия и авторы

Автор порта Milix для macOS — [ZullaX](https://github.com/ZullaX). Tilix для Linux создан Gerald Nunn и участниками проекта. Milix распространяется по [MPL‑2.0](../../LICENSE). Список авторов и использованных компонентов приведён в [CREDITS.md](../../CREDITS.md), условия использования значка и иконок — в [AppIcon.LICENSE](../../Resources/AppIcon.LICENSE).

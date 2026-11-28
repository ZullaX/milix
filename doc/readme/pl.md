<div align="center">
  <img src="../../Resources/AppIcon.png" alt="Ikona aplikacji Milix" width="104" height="104">
  <h1>Milix</h1>
  <p><strong>Terminal z kafelkowym układem paneli dla macOS</strong></p>
  <p>Dziel okna na panele, porządkuj sesje i wysyłaj dane do kilku terminali naraz.</p>
  <p><a href="https://github.com/ZullaX/milix/releases/latest/download/Milix-arm64.dmg">Pobierz dla Apple Silicon</a> · <a href="https://github.com/ZullaX/milix/releases/latest/download/Milix-x86_64.dmg">Pobierz dla Intel</a> · <a href="https://github.com/ZullaX/milix/releases">Wydania</a></p>
  <p><a href="../../README.md">English</a></p>
</div>

Milix to niezależna wersja [Tilix dla Linuksa](https://github.com/gnunn1/tilix), napisana od nowa dla macOS z użyciem Swift, AppKit i [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm).

## Instalacja

Milix wymaga **macOS 13 lub nowszego**. Pobierz plik DMG odpowiedni dla swojego Maca, otwórz go i przeciągnij Milix do folderu **Aplikacje**. Jeżeli obraz dysku jest nadal podłączony przy pierwszym uruchomieniu zainstalowanej aplikacji, Milix może go wysunąć i przenieść instalator do Kosza.

Zainstaluj raz **wersję v0.2.2 lub nowszą** z obrazu DMG, aby włączyć Sparkle. Następnie możesz wybrać **Milix → Sprawdź uaktualnienia…** lub włączyć automatyczną instalację przy zamykaniu aplikacji. Wydania publiczne mają podpis ad hoc. Zachowanie Gatekeepera zależy od ustawień bezpieczeństwa Maca. [Poradnik Apple dotyczący bezpiecznego otwierania aplikacji](https://support.apple.com/pl-pl/102445)

Domyślnym językiem interfejsu jest angielski. Aby go zmienić, wybierz **Milix → Ustawienia → Wygląd → Język**, po czym uruchom Milix ponownie.

## Funkcje

- Dziel terminale poziomo lub pionowo, przenoś panele i karty między oknami i przełączaj sesje za pomocą kart lub miniatur na pasku bocznym.
- Wysyłaj wprowadzane dane do terminali w sesji. Każdy panel ma własny przełącznik udziału w synchronizacji.
- Ustawiaj powłokę, czcionkę, paletę, przezroczystość i stałą siatkę dla poszczególnych paneli. Importuj i eksportuj schematy kolorów Tilix w formacie JSON.
- Zapisuj układy jako dokumenty `.tilix` i otwieraj je ponownie z Findera lub menu Plik.
- Otwieraj wysuwany terminal globalnym skrótem lub uruchamiaj Milix w folderze Findera za pomocą usługi **Open in Milix**.
- Przeszukuj historię przewijania, korzystaj z zakładek i wklejania zaawansowanego oraz wstawiaj hasła z pęku kluczy.

## Kompilacja i współpraca

Użyj Xcode i Swift 6.

```bash
git clone https://github.com/ZullaX/milix.git
cd milix
swift run Milix
swift test
./scripts/build_dmg.sh
```

Plik DMG trafia do katalogu `dist/`. Aby zbudować samą aplikację, użyj `./scripts/build_app.sh`. Informacje o rozwoju projektu znajdziesz w [spisie dokumentacji](../README.md), a wskazówki dotyczące tłumaczeń w [przewodniku lokalizacji](../localization.md).

## Licencja i autorzy

[ZullaX](https://github.com/ZullaX) rozwija Milix dla macOS. Oryginalny Tilix dla Linuksa stworzyli Gerald Nunn i współtwórcy. Milix jest dostępny na licencji [MPL‑2.0](../../LICENSE). Zobacz [listę autorów](../../CREDITS.md) i [informacje dotyczące ikon](../../Resources/AppIcon.LICENSE).

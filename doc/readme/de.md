# Milix

[English](../../README.md)

**Ein Terminal mit Kachelansicht für macOS**

Teile Terminals in Bereiche, organisiere Sitzungen und sende Eingaben gleichzeitig an mehrere Terminals.

[Download für Apple Silicon](https://github.com/ZullaX/milix/releases/latest/download/Milix-arm64.dmg) · [Download für Intel](https://github.com/ZullaX/milix/releases/latest/download/Milix-x86_64.dmg) · [Veröffentlichungen](https://github.com/ZullaX/milix/releases)

Milix ist eine eigenständige Neuimplementierung von [Tilix für Linux](https://github.com/gnunn1/tilix) für macOS. Es basiert auf Swift, AppKit und [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm).

## Installation

Milix benötigt **macOS 13 oder neuer**. Lade die DMG für deinen Mac herunter, öffne sie und ziehe Milix in **Programme**. Ist das Image beim ersten Start der installierten App noch eingebunden, kann Milix es auswerfen und das Installationsprogramm in den Papierkorb legen.

Installiere einmalig **v0.2.2 oder neuer** aus einer DMG, um Sparkle zu aktivieren. Wähle danach **Milix → Nach Updates suchen …** oder aktiviere die automatische Installation beim Beenden. Öffentliche Builds sind ad hoc signiert. Das Verhalten von Gatekeeper hängt von den Sicherheitseinstellungen deines Macs ab. [Apple-Anleitung zum sicheren Öffnen von Apps](https://support.apple.com/de-de/102445)

Die Oberfläche startet auf Englisch. Wähle deine Sprache unter **Milix → Einstellungen → Erscheinungsbild → Sprache** und starte Milix neu.

## Funktionen

- Teile Terminals horizontal oder vertikal, ziehe Bereiche und Tabs zwischen Fenstern und wechsle Sitzungen über Tabs oder Miniaturansichten in der Seitenleiste.
- Sende dieselbe Eingabe an eine Sitzung. Die Teilnahme lässt sich für jeden Bereich einzeln einstellen.
- Konfiguriere Shells, Schriften, Paletten, Transparenz und feste Terminalraster pro Bereich. Importiere oder exportiere Tilix-Farbschemata im JSON-Format.
- Sichere Layouts als `.tilix`-Dokumente und öffne sie im Finder oder im Menü **Ablage**.
- Öffne das ausklappbare Terminal mit einem globalen Kurzbefehl oder starte Milix mit **Open in Milix** in einem Finder-Ordner.
- Durchsuche den Verlauf, nutze Lesezeichen und erweitertes Einfügen und setze Passwörter aus dem Schlüsselbund ein.

## Bauen und beitragen

Verwende Xcode und Swift 6.

```bash
git clone https://github.com/ZullaX/milix.git
cd milix
swift run Milix
swift test
./scripts/build_dmg.sh
```

Die DMG landet in `dist/`. Verwende `./scripts/build_app.sh`, um nur die App zu bauen. Die [Entwicklungsdokumentation](../README.md) beschreibt das Projekt. Der [Lokalisierungsleitfaden](../localization.md) erklärt, wie du eine Übersetzung beisteuerst.

## Lizenz und Mitwirkende

[ZullaX](https://github.com/ZullaX) betreut Milix für macOS. Gerald Nunn und weitere Mitwirkende entwickelten das ursprüngliche Tilix für Linux. Milix steht unter der [MPL‑2.0](../../LICENSE). Siehe auch die [Mitwirkenden](../../CREDITS.md) und [Lizenzhinweise für Symbole](../../Resources/AppIcon.LICENSE).

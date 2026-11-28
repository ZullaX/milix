<div align="center">
  <img src="../../Resources/AppIcon.png" alt="Icona dell’app Milix" width="104" height="104">
  <h1>Milix</h1>
  <p><strong>Un terminale a riquadri per macOS</strong></p>
  <p>Dividi i riquadri, organizza le sessioni e invia l’input a più terminali contemporaneamente.</p>
  <p><a href="https://github.com/ZullaX/milix/releases/latest/download/Milix-arm64.dmg">Scarica per Apple Silicon</a> · <a href="https://github.com/ZullaX/milix/releases/latest/download/Milix-x86_64.dmg">Scarica per Intel</a> · <a href="https://github.com/ZullaX/milix/releases">Release</a></p>
  <p><a href="../../README.md">English</a></p>
</div>

Milix è una reimplementazione indipendente di [Tilix per Linux](https://github.com/gnunn1/tilix) per macOS, realizzata con Swift, AppKit e [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm).

## Installazione

Milix richiede **macOS 13 o versioni successive**. Scarica il DMG adatto al tuo Mac, aprilo e trascina Milix in **Applicazioni**. Se l’immagine disco è ancora montata al primo avvio dell’app installata, Milix può espellerla e spostare il file di installazione nel Cestino.

Installa una volta **la versione v0.2.2 o successiva** da un DMG per abilitare Sparkle. In seguito puoi scegliere **Milix → Verifica aggiornamenti…** oppure attivare l’installazione automatica all’uscita. Le build pubbliche usano una firma ad hoc. Il comportamento di Gatekeeper dipende dalle impostazioni di sicurezza del Mac. [Guida Apple per aprire le app in sicurezza](https://support.apple.com/it-it/102445)

L’interfaccia è inizialmente in inglese. Per cambiare lingua, apri **Milix → Impostazioni → Aspetto → Lingua**, quindi riavvia Milix.

## Funzionalità

- Dividi il terminale in orizzontale o in verticale, trascina riquadri e schede tra finestre e cambia sessione usando le schede o le miniature della barra laterale.
- Invia l’input a tutta la sessione, con un controllo per decidere quali riquadri partecipano.
- Configura shell, font, tavolozza, trasparenza e griglia fissa per ogni riquadro. Importa o esporta gli schemi colore di Tilix in formato JSON.
- Salva la disposizione come documento `.tilix` e riaprila dal Finder o dal menu File.
- Apri il terminale a discesa con una scorciatoia globale oppure avvia Milix in una cartella del Finder con **Open in Milix**.
- Cerca nella cronologia di scorrimento, usa i segnalibri e la modalità avanzata per incollare, e inserisci password dal portachiavi.

## Compilazione e contributi

Usa Xcode e Swift 6.

```bash
git clone https://github.com/ZullaX/milix.git
cd milix
swift run Milix
swift test
./scripts/build_dmg.sh
```

Il DMG viene scritto in `dist/`. Per compilare soltanto l’app, usa `./scripts/build_app.sh`. Consulta l’[indice della documentazione](../README.md) per lo sviluppo e la [guida alla localizzazione](../localization.md) per contribuire con una traduzione.

## Licenza e riconoscimenti

[ZullaX](https://github.com/ZullaX) mantiene Milix per macOS. Gerald Nunn e i collaboratori hanno creato il progetto originale Tilix per Linux. Milix è disponibile con licenza [MPL‑2.0](../../LICENSE). Consulta i [riconoscimenti](../../CREDITS.md) e le [note sulle icone](../../Resources/AppIcon.LICENSE).

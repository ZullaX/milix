# Milix

[English](../../README.md)

Milix es un terminal con paneles para macOS. Es una reimplementación independiente de [Tilix para Linux](https://github.com/gnunn1/tilix), desarrollada con Swift, AppKit y [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm).

[Descargar para Apple Silicon](https://github.com/ZullaX/milix/releases/latest/download/Milix-arm64.dmg) · [Descargar para Intel](https://github.com/ZullaX/milix/releases/latest/download/Milix-x86_64.dmg) · [Versiones](https://github.com/ZullaX/milix/releases)

## Instalación

Milix requiere **macOS 13 o posterior**. Abre el DMG correspondiente a tu Mac y arrastra Milix a **Aplicaciones**. Si la imagen de disco sigue montada cuando abras por primera vez la aplicación instalada, Milix puede expulsarla y mover el instalador a la papelera.

Instala **v0.2.2 o posterior** desde un DMG una vez para activar Sparkle. Después podrás elegir **Milix → Buscar actualizaciones…** o habilitar la instalación automática al salir. Las versiones públicas se firman de forma ad hoc. El comportamiento de Gatekeeper depende de los ajustes de seguridad de tu Mac. [Guía de Apple para abrir aplicaciones de forma segura](https://support.apple.com/es-es/102445)

La interfaz se inicia en inglés. Para cambiarla a español, abre **Milix → Preferences → Appearance → Language**, selecciona **Español** y reinicia Milix. En español, esta opción está en **Milix → Preferencias → Apariencia → Idioma**.

## Funciones

- Divide el terminal en horizontal o en vertical, arrastra paneles y pestañas entre ventanas y alterna entre sesiones mediante pestañas o miniaturas en la barra lateral.
- Envía la misma entrada a varios terminales de una sesión y decide qué paneles participan.
- Configura shells, tipos de letra, paletas, transparencia y cuadrículas fijas por panel. Importa o exporta esquemas de color de Tilix en JSON.
- Guarda distribuciones de paneles como documentos `.tilix` y vuelve a abrirlas desde Finder o el menú Archivo.
- Abre el terminal desplegable con un atajo global o inicia Milix en una carpeta de Finder con **Open in Milix**.
- Busca en el historial de desplazamiento, usa marcadores y pegado avanzado e inserta contraseñas del llavero.

## Compilación y contribuciones

Usa Xcode y Swift 6.

```bash
git clone https://github.com/ZullaX/milix.git
cd milix
swift run Milix
swift test
./scripts/build_dmg.sh
```

El DMG se guarda en `dist/`. Para compilar solo la aplicación, usa `./scripts/build_app.sh`. Consulta el [índice de documentación](../README.md) para desarrollar Milix y la [guía de localización](../localization.md) para aportar traducciones.

## Licencia y créditos

[ZullaX](https://github.com/ZullaX) mantiene Milix para macOS. Gerald Nunn y sus colaboradores crearon el Tilix original para Linux. Milix se distribuye bajo la licencia [MPL‑2.0](../../LICENSE). Consulta los [créditos](../../CREDITS.md) y los [avisos de los iconos](../../Resources/AppIcon.LICENSE).

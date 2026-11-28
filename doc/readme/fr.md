# Milix

[English](../../README.md)

**Un terminal en mosaïque pour macOS**

Scindez vos volets, organisez vos sessions et envoyez la même saisie à plusieurs terminaux.

[Télécharger pour Apple Silicon](https://github.com/ZullaX/milix/releases/latest/download/Milix-arm64.dmg) · [Télécharger pour Intel](https://github.com/ZullaX/milix/releases/latest/download/Milix-x86_64.dmg) · [Versions](https://github.com/ZullaX/milix/releases)

Milix est une réimplémentation indépendante de [Tilix pour Linux](https://github.com/gnunn1/tilix) sur macOS. Il repose sur Swift, AppKit et [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm).

## Installation

Milix nécessite **macOS 13 ou version ultérieure**. Téléchargez le DMG adapté à votre Mac, ouvrez-le et faites glisser Milix dans **Applications**. Si l’image disque est encore montée au premier lancement de l’application installée, Milix peut l’éjecter et placer le programme d’installation dans la corbeille.

Installez une fois **la version 0.2.2 ou ultérieure** depuis un DMG pour activer Sparkle. Choisissez ensuite **Milix → Rechercher des mises à jour…** ou activez l’installation automatique à la fermeture de Milix. Les versions publiques utilisent une signature ad hoc. Le comportement de Gatekeeper dépend des réglages de sécurité de votre Mac. [Guide Apple pour ouvrir des apps en toute sécurité](https://support.apple.com/fr-fr/102445)

L’interface s’affiche d’abord en anglais. Pour changer de langue, ouvrez **Milix → Réglages → Apparence → Langue**, puis relancez Milix.

## Fonctionnalités

- Scindez les terminaux horizontalement ou verticalement, déplacez les volets et les onglets entre fenêtres et changez de session depuis les onglets ou les vignettes de la barre latérale.
- Diffusez la saisie à toute une session et choisissez les volets qui y participent.
- Configurez le shell, la police, la palette, la transparence et la grille fixe de chaque volet. Importez ou exportez les jeux de couleurs Tilix au format JSON.
- Enregistrez les dispositions sous forme de documents `.tilix` et rouvrez-les dans le Finder ou via le menu **Fichier**.
- Affichez le terminal déroulant avec un raccourci global ou lancez Milix dans un dossier du Finder avec **Open in Milix**.
- Effectuez des recherches dans l’historique, utilisez les signets et le collage avancé, et insérez des mots de passe depuis le trousseau.

## Compilation et contributions

Utilisez Xcode et Swift 6.

```bash
git clone https://github.com/ZullaX/milix.git
cd milix
swift run Milix
swift test
./scripts/build_dmg.sh
```

Le DMG est créé dans `dist/`. Exécutez `./scripts/build_app.sh` pour compiler uniquement l’application. Consultez [l’index de la documentation](../README.md) pour le développement ou [le guide de localisation](../localization.md) pour proposer une traduction.

## Licence et crédits

[ZullaX](https://github.com/ZullaX) maintient Milix pour macOS. Gerald Nunn et les contributeurs ont créé le projet d’origine, Tilix pour Linux. Milix est disponible sous licence [MPL‑2.0](../../LICENSE). Consultez [les crédits](../../CREDITS.md) et [les mentions relatives aux icônes](../../Resources/AppIcon.LICENSE).

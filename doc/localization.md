# Localization

Milix starts in English. Choose another interface language under **Milix → Preferences → Appearance → Language** and restart the app.

The [localization directory](../Sources/MilixApp/Resources/Localization/) contains one UTF-8 `Localizable.strings` file per language. English is the source catalog and fallback.

1. Copy `en.lproj/Localizable.strings` to a directory named after the language tag, such as `nl.lproj`.
2. Translate the right-hand values. Keep the keys, format arguments such as `%@` and `%d`, escaped characters, and trailing semicolons. Use positional arguments if a translation needs to reorder them.
3. Register the language and its native name in [UIStrings.swift](../Sources/MilixApp/App/UIStrings.swift). The build script reads the catalog directories to populate the app bundle's supported languages.
4. Run `plutil -lint path/to/Localizable.strings` and `swift test`. Then select the language in a running copy of Milix, restart, and check menus, settings, and dialogs.
5. For a localized README, put the Markdown file in [readme/](readme/) and add its link to the [language list](../README.md).

When adding a new UI label, use `UIStrings.text` or `UIStrings.format` and add the source string to the English catalog. Update the other catalogs with the same key. Until a translation is available, an English value keeps the interface usable.

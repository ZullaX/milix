import Foundation
import MilixCore

enum UIStrings {
    private static let resources = Bundle.main.resourceURL
        .flatMap { Bundle(url: $0.appendingPathComponent("Milix_Milix.bundle")) } ?? .module

    struct Language {
        let code: String
        let name: String
    }

    static let languages = [
        Language(code: "en", name: "English"),
        Language(code: "de", name: "Deutsch"),
        Language(code: "es", name: "Español"),
        Language(code: "fr", name: "Français"),
        Language(code: "it", name: "Italiano"),
        Language(code: "pl", name: "Polski"),
        Language(code: "pt-BR", name: "Português (Brasil)"),
        Language(code: "ru", name: "Русский"),
        Language(code: "zh-Hans", name: "简体中文"),
        Language(code: "ja", name: "日本語"),
        Language(code: "ko", name: "한국어")
    ]

    // Keep the UI in one language while AppKit windows and menus are alive.
    static let activeLanguage = languages.first {
        $0.code == AppSettings.shared.interfaceLanguage
    }?.code ?? "en"

    static func catalogURL(language: String) -> URL? {
        guard let localization = resources.localizations.first(where: {
            $0.caseInsensitiveCompare(language) == .orderedSame
        }) else { return nil }
        return resources.url(forResource: localization, withExtension: "lproj")
    }

    private static let catalogs = Dictionary(uniqueKeysWithValues: languages.compactMap { language in
        catalogURL(language: language.code).flatMap(Bundle.init(url:)).map { (language.code, $0) }
    })

    static func text(_ key: String, language: String? = nil) -> String {
        let english = catalogs["en"]?.localizedString(forKey: key, value: key, table: nil) ?? key
        return catalogs[language ?? activeLanguage]?.localizedString(forKey: key, value: english, table: nil) ?? english
    }

    static func format(_ key: String, _ arguments: CVarArg...) -> String {
        String(format: text(key), arguments: arguments)
    }

    static func silenceMessage(seconds: Int, language: String? = nil) -> String {
        let formatter = MeasurementFormatter()
        formatter.locale = Locale(identifier: language ?? activeLanguage)
        formatter.unitOptions = .providedUnit
        formatter.unitStyle = .long
        formatter.numberFormatter.maximumFractionDigits = 0
        let duration = formatter.string(from: Measurement(value: Double(seconds), unit: UnitDuration.seconds))
        return String(format: text("No output for %@.", language: language), duration)
    }
}

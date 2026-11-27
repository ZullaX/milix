import Foundation

enum UIStrings {
    private static let resources = Bundle.main.resourceURL
        .flatMap { Bundle(url: $0.appendingPathComponent("Milix_Milix.bundle")) } ?? .module

    static func text(_ key: String, language: String? = nil) -> String {
        if let language,
           let url = resources.url(forResource: language, withExtension: "lproj"),
           let bundle = Bundle(url: url) {
            return bundle.localizedString(forKey: key, value: key, table: nil)
        }
        return resources.localizedString(forKey: key, value: key, table: nil)
    }

    static func format(_ key: String, _ arguments: CVarArg...) -> String {
        String(format: text(key), arguments: arguments)
    }

    static func silenceMessage(seconds: Int, language: String? = nil) -> String {
        let formatter = MeasurementFormatter()
        formatter.locale = Locale(identifier: language ?? resources.preferredLocalizations.first ?? "en")
        formatter.unitOptions = .providedUnit
        formatter.unitStyle = .long
        formatter.numberFormatter.maximumFractionDigits = 0
        let duration = formatter.string(from: Measurement(value: Double(seconds), unit: UnitDuration.seconds))
        return String(format: text("No output for %@.", language: language), duration)
    }
}

import XCTest
@testable import Milix
@testable import MilixCore

final class LocalizationTests: XCTestCase {
    func testEverySupportedLanguageHasACompleteCatalogWithMatchingFormatArguments() throws {
        func catalog(_ language: String) throws -> [String: String] {
            let directory = try XCTUnwrap(UIStrings.catalogURL(language: language), language)
            let data = try Data(contentsOf: directory.appendingPathComponent("Localizable.strings"))
            let plist = try PropertyListSerialization.propertyList(from: data, format: nil)
            return try XCTUnwrap(plist as? [String: String], language)
        }

        let arguments = try NSRegularExpression(pattern: "%(?:[0-9]+\\$)?([@d])")
        func formatArguments(_ string: String) -> [String] {
            arguments.matches(in: string, range: NSRange(string.startIndex..., in: string)).compactMap {
                Range($0.range(at: 1), in: string).map { String(string[$0]) }
            }
        }

        let english = try catalog("en")
        for language in UIStrings.languages where language.code != "en" {
            let translation = try catalog(language.code)
            XCTAssertEqual(Set(english.keys).subtracting(translation.keys), [], "Missing keys in \(language.code)")
            XCTAssertEqual(Set(translation.keys).subtracting(english.keys), [], "Extra keys in \(language.code)")
            for (key, value) in english {
                XCTAssertEqual(formatArguments(translation[key] ?? ""), formatArguments(value),
                               "\(language.code): \(key)")
            }
            XCTAssertNotEqual(UIStrings.text("New Session", language: language.code), "New Session", language.code)
        }
        XCTAssertEqual(UIStrings.text("New Session", language: "unavailable"), "New Session")
    }

    func testLanguageDefaultsToEnglishAndPersists() throws {
        let suite = "Milix.Tests.Localization." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let settings = AppSettings(defaults: defaults)
        XCTAssertEqual(settings.interfaceLanguage, "en")
        settings.interfaceLanguage = "zh-Hans"
        XCTAssertEqual(AppSettings(defaults: defaults).interfaceLanguage, "zh-Hans")
    }
}

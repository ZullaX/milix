// Tests for ColorSchemeStore — bundled / user loading, apply, round-trip
// License: MPL-2.0

import XCTest
@testable import MilixCore

final class ColorSchemeStoreTests: XCTestCase {

    // MARK: - Bundled schemes

    func testLoadBundledReturnsNineSchemes() {
        let schemes = ColorSchemeStore.loadBundled()
        XCTAssertEqual(schemes.count, 9, "Should return exactly 9 bundled schemes")
    }

    func testBundledSchemesHaveCorrectNames() {
        let names = ColorSchemeStore.loadBundled().map { $0.name }
        let expected = [
            "base16: Twilight (dark)",
            "Linux",
            "Material",
            "Monokai Dark",
            "Orchis",
            "Solarized Dark",
            "Solarized Light",
            "Tango",
            "Yaru"
        ]
        XCTAssertEqual(names, expected, "Bundled scheme names should match expected list")
    }

    func testAllBundledSchemesHavePaletteCount16() {
        for scheme in ColorSchemeStore.loadBundled() {
            XCTAssertEqual(scheme.palette.count, 16,
                           "Scheme \"\(scheme.name)\" palette should have 16 elements")
        }
    }

    // MARK: - Linux scheme specific

    func testLinuxSchemeDecodesWithoutForegroundBackground() {
        guard let linux = ColorSchemeStore.scheme(named: "Linux") else {
            XCTFail("Linux scheme should be found")
            return
        }
        XCTAssertTrue(linux.useThemeColors, "Linux scheme should have useThemeColors == true")
        XCTAssertNil(linux.foregroundColor, "Linux scheme should not have foregroundColor")
        XCTAssertNil(linux.backgroundColor, "Linux scheme should not have backgroundColor")
    }

    // MARK: - scheme(named:)

    func testSchemeNamedFindsExisting() {
        let found = ColorSchemeStore.scheme(named: "Tango")
        XCTAssertNotNil(found, "scheme(named:) should find existing scheme")
        XCTAssertEqual(found?.name, "Tango")
    }

    func testSchemeNamedReturnsNilForUnknown() {
        let found = ColorSchemeStore.scheme(named: "DoesNotExist")
        XCTAssertNil(found, "scheme(named:) should return nil for unknown name")
    }

    // MARK: - apply

    func testApplyWritesColorsForRegularScheme() {
        let scheme = ColorSchemeStore.scheme(named: "Solarized Dark")!
        var values: [String: Any] = [:]
        ColorSchemeStore.apply(scheme, values: &values)

        XCTAssertEqual(values["foreground-color"] as? String, "#839496")
        XCTAssertEqual(values["background-color"] as? String, "#002B36")
        XCTAssertTrue(values["palette"] is [String], "palette should be [String]")
        XCTAssertEqual(values["use-theme-colors"] as? Bool, false)
    }

    func testApplyWritesOnlyThemeAndPaletteForLinuxScheme() {
        let scheme = ColorSchemeStore.scheme(named: "Linux")!
        var values: [String: Any] = [:]
        ColorSchemeStore.apply(scheme, values: &values)

        XCTAssertTrue(values["use-theme-colors"] as? Bool == true)
        XCTAssertTrue(values["palette"] is [String])
        XCTAssertNil(values["foreground-color"], "Linux scheme should NOT write foreground-color")
        XCTAssertNil(values["background-color"], "Linux scheme should NOT write background-color")
    }

    // MARK: - loadUser round-trip

    func testLoadUserRoundTrip() {
        // Create temp directory structure: <temp>/schemes/
        let tempBase = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let schemesDir = tempBase.appendingPathComponent("schemes", isDirectory: true)
        try? FileManager.default.createDirectory(at: schemesDir, withIntermediateDirectories: true)

        // Inject PathConfiguration
        let original = PathConfiguration.current
        PathConfiguration.current = PathConfiguration(applicationSupport: tempBase)

        // Write a valid scheme JSON
        let schemeJson: [String: Any] = [
            "name": "TestRoundTrip",
            "comment": "Round-trip test scheme",
            "use-theme-colors": false,
            "foreground-color": "#AABBCC",
            "background-color": "#112233",
            "palette": Array(repeating: "#000000", count: 16)
        ]

        let data = try? JSONSerialization.data(withJSONObject: schemeJson, options: [.prettyPrinted, .sortedKeys])
        try? data?.write(to: schemesDir.appendingPathComponent("test_round_trip.json"))

        // Load and verify
        let schemes = ColorSchemeStore.loadUser()
        let testScheme = schemes.first { $0.name == "TestRoundTrip" }
        XCTAssertNotNil(testScheme, "loadUser() should find the written scheme")
        XCTAssertEqual(testScheme?.foregroundColor, "#AABBCC")
        XCTAssertEqual(testScheme?.backgroundColor, "#112233")
        XCTAssertEqual(testScheme?.palette.count, 16)

        // Restore original configuration
        PathConfiguration.current = original

        // Clean up
        try? FileManager.default.removeItem(at: tempBase)
    }

    func testImportExportAndMatchTilixAccentColors() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let original = PathConfiguration.current
        PathConfiguration.current = PathConfiguration(applicationSupport: folder)
        defer {
            PathConfiguration.current = original
            try? FileManager.default.removeItem(at: folder)
        }

        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("accents.json")
        let scheme = try XCTUnwrap(ColorSchemeStore.scheme(named: "Solarized Dark"))
        var profile = ProfileStore().createProfile(name: "Accents")
        ColorSchemeStore.apply(scheme, to: &profile)
        profile.highlightColorsSet = true
        profile.highlightForegroundColor = "#123456"
        profile.cursorColorsSet = true
        profile.cursorBackgroundColor = "#224466"
        profile.badgeColorSet = true
        profile.badgeColor = "#aabbcc"
        profile.boldColorSet = true
        profile.boldColor = "#abcdef"
        try ColorSchemeStore.export(profile, name: "Accents", to: url)

        let imported = try ColorSchemeStore.importScheme(from: url)
        var applied = ProfileStore().createProfile(name: "Applied")
        ColorSchemeStore.apply(imported, to: &applied)
        XCTAssertTrue(applied.highlightColorsSet)
        XCTAssertEqual(applied.highlightForegroundColor, "#123456")
        XCTAssertTrue(applied.cursorColorsSet)
        XCTAssertEqual(applied.cursorBackgroundColor, "#224466")
        XCTAssertTrue(applied.badgeColorSet)
        XCTAssertEqual(applied.badgeColor, "#aabbcc")
        XCTAssertTrue(applied.boldColorSet)
        XCTAssertEqual(applied.boldColor, "#abcdef")
        XCTAssertEqual(ColorSchemeStore.matching(applied, among: ColorSchemeStore.allSchemes())?.name, "Accents")
        applied.palette[0] = "#135792"
        XCTAssertNil(ColorSchemeStore.matching(applied, among: ColorSchemeStore.allSchemes()))
    }

    // MARK: - Corrupted JSON handling

    func testCorruptedJsonIsSkippedWithWarning() {
        let tempBase = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let schemesDir = tempBase.appendingPathComponent("schemes", isDirectory: true)
        try? FileManager.default.createDirectory(at: schemesDir, withIntermediateDirectories: true)

        let original = PathConfiguration.current
        PathConfiguration.current = PathConfiguration(applicationSupport: tempBase)

        // Write a malformed JSON file
        let badPath = schemesDir.appendingPathComponent("corrupted.json")
        try? "this is not valid json {{{".write(to: badPath, atomically: true, encoding: .utf8)

        // Should not crash and should return empty result
        let schemes = ColorSchemeStore.loadUser()
        XCTAssertTrue(schemes.isEmpty, "Corrupted JSON should be skipped")

        PathConfiguration.current = original
        try? FileManager.default.removeItem(at: tempBase)
    }
}

import Foundation
import XCTest
@testable import MilixCore

final class AppSettingsMigrationTests: XCTestCase {
    func testMilixImportsLegacyPreferencesOnceWithoutReplacingNewValues() throws {
        let legacy = UUID().uuidString
        let current = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: current))
        defer {
            defaults.removePersistentDomain(forName: legacy)
            defaults.removePersistentDomain(forName: current)
        }

        defaults.setPersistentDomain([
            "theme-variant": "dark",
            "use-tabs": true,
            "keybindings": "{\"terminal-copy\":\"<Primary>c\"}",
            "installer-cleanup-old": true
        ], forName: legacy)
        defaults.setPersistentDomain(["theme-variant": "light"], forName: current)
        AppSettings.importLegacyPreferences(defaults: defaults, oldDomain: legacy, newDomain: current)

        var imported = try XCTUnwrap(defaults.persistentDomain(forName: current))
        XCTAssertEqual(imported["theme-variant"] as? String, "light")
        XCTAssertEqual(imported["use-tabs"] as? Bool, true)
        XCTAssertNotNil(imported["keybindings"])
        XCTAssertNil(imported["installer-cleanup-old"])

        imported["use-tabs"] = false
        defaults.setPersistentDomain(imported, forName: current)
        AppSettings.importLegacyPreferences(defaults: defaults, oldDomain: legacy, newDomain: current)
        XCTAssertEqual(defaults.persistentDomain(forName: current)?["use-tabs"] as? Bool, false)
    }
}

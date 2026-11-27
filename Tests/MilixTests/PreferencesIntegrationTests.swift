import AppKit
import XCTest
@testable import Milix
@testable import MilixCore

final class PreferencesIntegrationTests: XCTestCase {
    @MainActor
    func testPreferencesWindowAndProfileSchemePersistence() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TILIX_RUN_APPKIT_SMOKE"] == "1")
        let app = NSApplication.shared
        let paths = PathConfiguration.current
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        PathConfiguration.current = PathConfiguration(applicationSupport: folder)
        let suite = "Milix.PreferencesTest." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer {
            defaults.removePersistentDomain(forName: suite)
            PathConfiguration.current = paths
            try? FileManager.default.removeItem(at: folder)
        }
        let settings = AppSettings(defaults: defaults)
        settings.registerDefaults()
        let profiles = ProfileStore()
        let controller = AppWindowController(profiles: profiles, settings: settings, preferredScreen: try AppKitSmokeDisplay.selected())
        controller.launch()
        defer { controller.window?.close() }
        controller.showPreferences()
        let prefs = try XCTUnwrap(app.windows.first { $0.title == UIStrings.text("Milix Preferences") && $0.isVisible })
        defer { prefs.close() }
        try AppKitSmokeDisplay.assertPlacement(prefs)
        let content = try XCTUnwrap(prefs.contentView)
        XCTAssertGreaterThan(content.bounds.width, 760)
        prefs.setContentSize(prefs.contentMinSize)
        content.layoutSubtreeIfNeeded()
        XCTAssertGreaterThanOrEqual(content.bounds.width, 760)
        func containsNativeTabs(_ view: NSView) -> Bool {
            view is NSTabView || view.subviews.contains(where: containsNativeTabs)
        }
        XCTAssertFalse(containsNativeTabs(content))
        XCTAssertTrue(controller.performAction("terminal-profile-preference"))
        content.layoutSubtreeIfNeeded()
        XCTAssertTrue(prefs.isVisible)
        XCTAssertFalse(containsNativeTabs(content))

        let original = try XCTUnwrap(controller.activeSession?.activeTerminal)
        let initialID = profiles.defaultProfileID
        profiles.deleteProfile(id: initialID)
        XCTAssertEqual(profiles.allProfileIDs(), [initialID])
        let new = profiles.createProfile(name: "Reviewed")
        let copy = profiles.duplicateProfile(id: new.id)
        profiles.deleteProfile(id: copy.id)
        XCTAssertEqual(profiles.allProfileIDs(), [initialID, new.id])
        profiles.defaultProfileID = new.id
        var edited = profiles.profile(id: new.id)
        edited.name = "Renamed"
        let scheme = try XCTUnwrap(ColorSchemeStore.allSchemes().first { $0.name.lowercased().contains("solarized") })
        ColorSchemeStore.apply(scheme, to: &edited)
        try profiles.update(edited, id: new.id)
        let reloaded = profiles.profile(id: new.id)
        XCTAssertEqual(reloaded.name, "Renamed")
        XCTAssertEqual(reloaded.palette, scheme.palette)
        XCTAssertEqual(reloaded.palette.count, 16)
        original.selectProfile(id: new.id)
        XCTAssertTrue(original.isRunning)
        XCTAssertEqual(original.profileID, new.id)
    }
}

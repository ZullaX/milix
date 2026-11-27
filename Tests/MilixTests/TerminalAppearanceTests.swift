import AppKit
import class SwiftTerm.TerminalView
import XCTest
@testable import Milix
@testable import MilixCore

final class TerminalAppearanceTests: XCTestCase {
    @MainActor
    func testThemePaletteTracksAppearanceAndPreservesExplicitColors() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TILIX_RUN_APPKIT_SMOKE"] == "1",
                          "Run explicitly in a macOS GUI session to exercise live AppKit appearance changes.")
        let application = NSApplication.shared
        let previousAppearance = application.appearance
        let previousPaths = PathConfiguration.current
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        PathConfiguration.current = PathConfiguration(applicationSupport: folder)
        let suite = "Milix.Appearance." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer {
            application.appearance = previousAppearance
            defaults.removePersistentDomain(forName: suite)
            PathConfiguration.current = previousPaths
            try? FileManager.default.removeItem(at: folder)
        }

        let settings = AppSettings(defaults: defaults)
        settings.themeVariant = .dark
        let profiles = ProfileStore()
        let id = profiles.defaultProfileID
        var profile = profiles.profile(id: id)
        profile.backgroundTransparencyPercent = 20
        try profiles.update(profile, id: id)
        let host = MilixApp(profiles: profiles, settings: settings, preferredScreen: try AppKitSmokeDisplay.selected())
        host.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        defer { host.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification)) }
        let terminal = try XCTUnwrap(host.appWindow?.activeSession?.activeTerminal?.terminalView as? TerminalView)
        func red(_ color: NSColor) -> Double { Double(color.usingColorSpace(.sRGB)?.redComponent ?? -1) }
        func waitFor(_ predicate: () -> Bool) -> Bool {
            let deadline = Date().addingTimeInterval(2)
            while !predicate(), Date() < deadline {
                RunLoop.main.run(until: Date().addingTimeInterval(0.01))
            }
            return predicate()
        }

        XCTAssertTrue(waitFor { red(terminal.nativeBackgroundColor) < 0.3 })
        XCTAssertGreaterThan(red(terminal.nativeForegroundColor), 0.7)
        settings.themeVariant = .light
        XCTAssertTrue(waitFor { red(terminal.nativeBackgroundColor) > 0.7 })
        XCTAssertLessThan(red(terminal.nativeForegroundColor), 0.3)

        XCTAssertEqual(terminal.backgroundOpacity, 0.8, accuracy: 0.001)

        profile.useThemeColors = false
        profile.backgroundColor = "#80A0C0"
        profile.foregroundColor = "#D0E0F0"
        try profiles.update(profile, id: id)
        settings.themeVariant = .dark
        XCTAssertTrue(waitFor { terminal.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua })
        XCTAssertEqual(red(terminal.nativeBackgroundColor), 128.0 / 255, accuracy: 0.001)
        XCTAssertEqual(red(terminal.nativeForegroundColor), 208.0 / 255, accuracy: 0.001)

        profile.useThemeColors = true
        try profiles.update(profile, id: id)
        XCTAssertTrue(waitFor { red(terminal.nativeBackgroundColor) < 0.3 })
    }
}

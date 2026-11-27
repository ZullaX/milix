import AppKit
import Carbon
import XCTest
@testable import Milix
@testable import MilixCore

final class QuakeIntegrationTests: XCTestCase {
    func testShellSignalsAndForegroundCompletionAreDeduplicated() {
        var parser = ShellSignalParser()
        XCTAssertTrue(parser.collect(Array("ignored\u{1B}]133;D;".utf8)[...]).isEmpty)
        XCTAssertEqual(parser.collect(Array("7\u{1B}\\\u{1B}]133;A\u{7}".utf8)[...]), [.completed(7), .marker])
        var tracker = ActiveProcessTracker()
        XCTAssertNil(tracker.observe(foreground: 22, shell: 21))
        XCTAssertEqual(tracker.observe(foreground: 21, shell: 21), 22)
        XCTAssertNil(tracker.observe(foreground: 21, shell: 21))
        tracker.recordShellIntegration()
        XCTAssertNil(tracker.observe(foreground: 22, shell: 21))
        XCTAssertNil(tracker.observe(foreground: 21, shell: 21))
        XCTAssertNotNil(ProcessMonitor.name(pid: ProcessInfo.processInfo.processIdentifier))
    }

    @MainActor
    func testCarbonHotkeyRegistrationDispatchesCallback() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TILIX_RUN_APPKIT_SMOKE"] == "1")
        _ = NSApplication.shared
        var calls = 0
        let key = GlobalHotKey { calls += 1 }
        try key.register("<Ctrl><Alt><Shift>F20")
        var event: EventRef?
        XCTAssertEqual(CreateEvent(nil, OSType(kEventClassKeyboard), UInt32(kEventHotKeyPressed),
                                   GetCurrentEventTime(), 0, &event), noErr)
        let native = try XCTUnwrap(event)
        defer { ReleaseEvent(native) }
        var identity = EventHotKeyID(signature: 0x544C5851, id: 1)
        XCTAssertEqual(SetEventParameter(native, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                         MemoryLayout<EventHotKeyID>.size, &identity), noErr)
        XCTAssertEqual(SendEventToEventTarget(native, GetApplicationEventTarget()), noErr)
        XCTAssertTrue(wait { calls == 1 })
        withExtendedLifetime(key) {}
    }

    @MainActor
    func testQuakeRestoresSamePTYAndHidesAfterFocusDelay() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TILIX_RUN_APPKIT_SMOKE"] == "1")
        let app = NSApplication.shared
        let paths = PathConfiguration.current
        let base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        PathConfiguration.current = PathConfiguration(applicationSupport: base)
        defer { PathConfiguration.current = paths; try? FileManager.default.removeItem(at: base) }
        let suite = "Milix.Tests.Quake." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = AppSettings(defaults: defaults)
        settings.quakeWidthPercent = 60
        settings.quakeHeightPercent = 35
        settings.quakeAlignment = .right
        settings.quakeDisableAnimation = true
        settings.quakeKeepOnTop = true
        let preferred = try AppKitSmokeDisplay.selected()
        let coordinator = try SingleInstanceCoordinator(namespace: "test", group: nil, baseDirectory: base)
        XCTAssertTrue(try coordinator.claimPrimary())
        let secondary = try SingleInstanceCoordinator(namespace: "test", group: nil, baseDirectory: base)
        let host = MilixApp(profiles: ProfileStore(), settings: settings, coordinator: coordinator, preferredScreen: preferred)
        host.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        defer { host.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification)) }
        let normal = try XCTUnwrap(host.appWindow)
        host.toggleQuake()
        let quake = try XCTUnwrap(host.appWindow)
        let panel = try XCTUnwrap(quake.window as? QuakePanel)
        let terminal = try XCTUnwrap(quake.activeSession?.activeTerminal)
        XCTAssertTrue(panel.isVisible)
        XCTAssertTrue(terminal.isRunning)
        XCTAssertEqual(panel.level, .floating)
        try AppKitSmokeDisplay.assertPlacement(panel)
        let screen = try XCTUnwrap(panel.screen)
        XCTAssertEqual(panel.frame.width, floor(screen.visibleFrame.width * 0.6), accuracy: 1)
        XCTAssertEqual(panel.frame.maxX, screen.visibleFrame.maxX, accuracy: 1)
        XCTAssertEqual(panel.frame.maxY, screen.visibleFrame.maxY, accuracy: 1)

        XCTAssertFalse(try secondary.claimPrimary())
        let quakeCommand = try CommandLineParams(arguments: ["-q"])
        try secondary.forward(quakeCommand)
        XCTAssertTrue(wait { !panel.isVisible })
        XCTAssertTrue(terminal.isRunning)
        try secondary.forward(quakeCommand)
        XCTAssertTrue(wait { panel.isVisible })
        XCTAssertTrue(quake.activeSession?.activeTerminal === terminal)
        settings.quakeHideLoseFocus = true
        settings.quakeHideLoseFocusDelay = 180
        normal.window?.makeKeyAndOrderFront(nil)
        if panel.isKeyWindow { panel.resignKey() }
        NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: panel)
        XCTAssertTrue(panel.isVisible)
        XCTAssertTrue(wait { !panel.isVisible })
        XCTAssertTrue(terminal.isRunning)
        XCTAssertTrue(normal.window?.isVisible == true)
        panel.close()
        normal.window?.close()
        _ = app
    }

    @MainActor
    func testBackgroundShellSignalAndSilenceReachNotificationSink() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TILIX_RUN_APPKIT_SMOKE"] == "1")
        _ = NSApplication.shared
        let paths = PathConfiguration.current
        let base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        PathConfiguration.current = PathConfiguration(applicationSupport: base)
        defer { PathConfiguration.current = paths; try? FileManager.default.removeItem(at: base) }
        let suite = "Milix.Tests.Notices." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = AppSettings(defaults: defaults)
        settings.registerDefaults()
        settings.notifyOnProcessComplete = true
        settings.processMonitor = true
        let profiles = ProfileStore()
        let profileID = profiles.defaultProfileID
        var profile = profiles.profile(id: profileID)
        profile.notifySilenceThreshold = 1
        try profiles.update(profile, id: profileID)
        var notices: [(String, String, String)] = []
        let controller = AppWindowController(profiles: profiles, settings: settings,
                                              preferredScreen: try AppKitSmokeDisplay.selected(),
                                              postNotification: { notices.append(($0, $1, $2)) })
        let background = controller.createSession(profileID: profileID, workingDirectory: nil,
                                                  command: "/bin/zsh -f -c 'sleep 0.5; printf \"\\033]133;D;17\\007\"; read _'")
        let terminal = try XCTUnwrap(background.activeTerminal)
        controller.launch()
        defer { controller.window?.close() }
        try AppKitSmokeDisplay.assertPlacement(try XCTUnwrap(controller.window))
        let foreground = controller.createSession(profileID: profileID, workingDirectory: nil)
        let foregroundTerminal = try XCTUnwrap(foreground.activeTerminal)
        foregroundTerminal.overrideTitle = "${activeProcess}"
        let input = try XCTUnwrap(foregroundTerminal.terminalView as? NSTextInputClient)
        input.insertText("/bin/sleep 1.5\r", replacementRange: NSRange(location: NSNotFound, length: 0))
        XCTAssertTrue(wait { foregroundTerminal.terminalTitle == "sleep" })
        terminal.perform(.monitorSilence)
        XCTAssertTrue(wait { notices.contains { $0.1 == UIStrings.text("Command completed") && $0.2.contains("17") } })
        XCTAssertTrue(wait { notices.contains { $0.0 == terminal.uuid + ".silence" } })
        RunLoop.main.run(until: Date().addingTimeInterval(0.35))
        XCTAssertEqual(notices.filter { $0.0 == terminal.uuid + ".silence" }.count, 1)
    }

    private func wait(_ condition: () -> Bool) -> Bool {
        let until = Date().addingTimeInterval(4)
        repeat {
            if condition() { return true }
            RunLoop.main.run(until: Date().addingTimeInterval(0.03))
        } while Date() < until
        return false
    }
}

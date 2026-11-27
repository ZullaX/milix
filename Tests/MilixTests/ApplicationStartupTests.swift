import AppKit
import XCTest
@testable import Milix
@testable import MilixCore

final class ApplicationStartupTests: XCTestCase {
    func testCommandLinePreservesCallerDirectoryAndShellArguments() throws {
        let command = try CommandLineParams(arguments: ["-w", "sub/../cwd", "-p", "Work", "-t", "Build",
                                                        "--geometry=90x32-12+30", "-e", "printf '%s' test"], directory: "/tmp")
        XCTAssertEqual(command.workingDirectory, "/tmp/cwd")
        XCTAssertEqual(command.profile, "Work")
        XCTAssertEqual(command.title, "Build")
        XCTAssertEqual(command.geometry?.columns, 90)
        XCTAssertEqual(command.geometry?.x, -12)
        XCTAssertEqual(command.command, "printf '%s' test")
        let execute = try CommandLineParams(arguments: ["-x", "/bin/echo", "a'b", "", "--profile"])
        XCTAssertEqual(try TerminalCommand.split(try XCTUnwrap(execute.command)), ["/bin/echo", "a'b", "", "--profile"])
        XCTAssertEqual(try CommandLineParams(arguments: ["-s", "one", "--session=two"], directory: "/tmp").sessionFiles,
                       ["/tmp/one", "/tmp/two"])
        XCTAssertThrowsError(try CommandLineParams(arguments: ["-s", "one", "-w", "/tmp"]))
        XCTAssertThrowsError(try CommandLineParams(arguments: ["-q", "--minimize"]))
        XCTAssertThrowsError(try CommandLineParams(arguments: ["--geometry=0x40"]))
    }

    func testSingleInstanceQueueAndModeRouting() throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: base) }
        let primary = try SingleInstanceCoordinator(namespace: "test", group: nil, baseDirectory: base)
        let secondary = try SingleInstanceCoordinator(namespace: "test", group: nil, baseDirectory: base)
        let grouped = try SingleInstanceCoordinator(namespace: "test", group: "other", baseDirectory: base)
        XCTAssertTrue(try primary.claimPrimary())
        XCTAssertFalse(try secondary.claimPrimary())
        XCTAssertTrue(try grouped.claimPrimary())
        let params = try CommandLineParams(arguments: ["-t", "Split", "-w", "/tmp"])
        try secondary.forward(params)
        XCTAssertEqual(primary.pendingRequests(), [params])
        XCTAssertTrue(primary.pendingRequests().isEmpty)
        XCTAssertEqual(NewInstanceModeHandler.destination(for: params, mode: .newSession, hasWindow: true), .session)
        XCTAssertEqual(NewInstanceModeHandler.destination(for: params, mode: .splitRight, hasWindow: true), .splitRight)
        XCTAssertEqual(NewInstanceModeHandler.destination(for: params, mode: .focusWindow, hasWindow: false), .window)
    }

    func testGTKAccelerators() {
        XCTAssertEqual(GTKAccelerator("<Primary><Shift>T")?.modifiers, [.command, .shift])
        XCTAssertEqual(GTKAccelerator("<Primary><Shift>T")?.key, "t")
        XCTAssertEqual(GTKAccelerator("<Ctrl><Alt>Right")?.key, "\u{F703}")
        XCTAssertEqual(GTKAccelerator("<Super>F12")?.modifiers, [.command])
        XCTAssertEqual(GTKAccelerator("<Shift><Ctrl>ISO_Left_Tab")?.key, "\t")
        for source in ["<Primary><Shift>T", "<Ctrl><Alt>Right", "<Super>F12", "<Shift><Ctrl>ISO_Left_Tab", "<Ctrl>plus"] {
            if let parsed = GTKAccelerator(source) { XCTAssertEqual(GTKAccelerator(parsed.gtkString), parsed) }
            else { XCTFail(source) }
        }
        XCTAssertNil(GTKAccelerator("disabled"))
        XCTAssertNil(GTKAccelerator("<Bogus>x"))
    }

    @MainActor
    func testStoredShortcutsRouteToWindowAndTerminal() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TILIX_RUN_APPKIT_SMOKE"] == "1")
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let previous = PathConfiguration.current
        PathConfiguration.current = PathConfiguration(applicationSupport: base)
        let suite = "Milix.ShortcutsTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer {
            defaults.removePersistentDomain(forName: suite)
            PathConfiguration.current = previous
            try? FileManager.default.removeItem(at: base)
        }
        let settings = AppSettings(defaults: defaults)
        settings.registerDefaults()
        let profiles = ProfileStore()
        let window = AppWindowController(profiles: profiles, settings: settings, preferredScreen: try AppKitSmokeDisplay.selected())
        window.launch()
        defer { window.window?.close() }
        let first = try XCTUnwrap(window.activeSession)
        let second = window.createSession(profileID: profiles.defaultProfileID, workingDirectory: nil)
        let native = try XCTUnwrap(window.window)
        try AppKitSmokeDisplay.assertPlacement(native)
        let router = ActionRouter(window: window)
        let store = KeybindingsStore(suiteName: suite)
        let manager = ShortcutManager(settings: settings, profiles: profiles, bindings: { KeybindingsStore(suiteName: suite) }) { router }

        func send(_ id: String) throws -> Bool {
            let accelerator = try XCTUnwrap(GTKAccelerator(store.shortcut(for: id)), id)
            let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero,
                                                       modifierFlags: accelerator.modifiers, timestamp: 0,
                                                       windowNumber: native.windowNumber, context: nil,
                                                       characters: accelerator.key, charactersIgnoringModifiers: accelerator.key,
                                                       isARepeat: false, keyCode: 0))
            return manager.handle(event)
        }

        XCTAssertTrue(try send("win-switch-to-session-0"))
        XCTAssertTrue(window.activeSession === first)
        XCTAssertTrue(try send("win-switch-to-session-1"))
        XCTAssertTrue(window.activeSession === second)
        XCTAssertTrue(try send("win-switch-to-previous-session"))
        XCTAssertTrue(window.activeSession === first)
        for id in ["session-add-right", "session-add-down", "session-add-auto"] {
            XCTAssertTrue(try send(id), id)
        }
        XCTAssertEqual(first.terminalUUIDs().count, 4)
        for id in [
            "session-switch-to-terminal-0", "session-switch-to-terminal-1",
            "session-switch-to-next-terminal", "session-switch-to-previous-terminal",
            "session-switch-to-terminal-left", "session-switch-to-terminal-right",
            "session-resize-terminal-right", "session-resize-terminal-left",
            "terminal-select-all", "terminal-zoom-in", "terminal-zoom-out", "terminal-zoom-normal",
            "terminal-scroll-up", "terminal-scroll-down", "terminal-page-up", "terminal-page-down",
            "terminal-toggle-margin", "terminal-maximize", "win-view-sidebar"
        ] { XCTAssertTrue(try send(id), id) }
        XCTAssertNotNil(first.maximizedUUID)
        XCTAssertTrue(first.activeTerminal?.marginEnabled == true)
        XCTAssertFalse(router.execute(actionId: "terminal-unknown-action"))
        var edited = KeybindingsStore(suiteName: suite)
        edited.setShortcut("<Primary><Shift>j", for: "session-add-right")
        XCTAssertFalse(try send("session-add-right"))
        let rebound = try XCTUnwrap(GTKAccelerator(edited.shortcut(for: "session-add-right")))
        let reboundEvent = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: rebound.modifiers,
                                                         timestamp: 0, windowNumber: native.windowNumber, context: nil,
                                                         characters: rebound.key, charactersIgnoringModifiers: rebound.key,
                                                         isARepeat: false, keyCode: 0))
        XCTAssertTrue(manager.handle(reboundEvent))
        XCTAssertEqual(first.terminalUUIDs().count, 5)
        settings.acceleratorsEnabled = false
        XCTAssertFalse(manager.handle(reboundEvent))
        XCTAssertEqual(first.terminalUUIDs().count, 5)
    }
}

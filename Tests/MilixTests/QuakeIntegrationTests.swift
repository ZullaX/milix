import AppKit
import Carbon
import XCTest
import UserNotifications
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

    func testQuakeDisplaySelectionAndSpacesPolicies() {
        let frames = [
            NSRect(x: 0, y: 0, width: 1200, height: 900),
            NSRect(x: -1600, y: 250, width: 1600, height: 1000),
            NSRect(x: 1200, y: -900, width: 1400, height: 900),
        ]
        XCTAssertEqual(QuakeController.displayIndex(frames: frames, pointer: NSPoint(x: -200, y: 500), configuredIndex: 2), 1)
        XCTAssertEqual(QuakeController.displayIndex(frames: frames, pointer: NSPoint(x: 1400, y: -200), configuredIndex: 0), 2)
        XCTAssertEqual(QuakeController.displayIndex(frames: frames, pointer: NSPoint(x: -30, y: 1100), configuredIndex: 0), 1)
        XCTAssertEqual(QuakeController.displayIndex(frames: frames, pointer: nil, configuredIndex: 2), 2)
        XCTAssertEqual(QuakeController.displayIndex(frames: [frames[0]], pointer: nil, configuredIndex: 2), 0)
        XCTAssertNil(QuakeController.displayIndex(frames: [], pointer: .zero, configuredIndex: 0))

        for all in [true, false] {
            let behavior = QuakeController.collectionBehavior(allWorkspaces: all)
            XCTAssertTrue(behavior.contains(.canJoinAllApplications))
            XCTAssertTrue(behavior.contains(.fullScreenAuxiliary))
            XCTAssertEqual(behavior.contains(.canJoinAllSpaces), all)
            XCTAssertEqual(behavior.contains(.moveToActiveSpace), !all)
        }
    }

    @MainActor
    func testQuakeAppearsInAnActualFullScreenSpace() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TILIX_RUN_FULLSCREEN_SMOKE"] == "1",
                          "Run explicitly on a Mac with an interactive desktop.")
        _ = NSApplication.shared
        let paths = PathConfiguration.current
        let base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        PathConfiguration.current = PathConfiguration(applicationSupport: base)
        defer { PathConfiguration.current = paths; try? FileManager.default.removeItem(at: base) }
        let suite = "Milix.Tests.QuakeFullScreen." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = AppSettings(defaults: defaults)
        settings.quakeDisableAnimation = true
        settings.quakeKeepOnTop = true
        settings.quakeShowOnAllWorkspaces = false
        let host = MilixApp(profiles: ProfileStore(), settings: settings, preferredScreen: try AppKitSmokeDisplay.selected())
        host.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        let normal = try XCTUnwrap(host.appWindow?.window)
        var quakeWindow: NSWindow?
        defer {
            quakeWindow?.close()
            if normal.styleMask.contains(.fullScreen) {
                normal.toggleFullScreen(nil)
                _ = wait { !normal.styleMask.contains(.fullScreen) }
            }
            normal.close()
            host.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification))
        }
        normal.toggleFullScreen(nil)
        XCTAssertTrue(wait { normal.styleMask.contains(.fullScreen) && normal.isOnActiveSpace })
        host.toggleQuake()
        let controller = try XCTUnwrap(host.appWindow)
        let quake = try XCTUnwrap(controller.window as? QuakePanel)
        quakeWindow = quake
        let shell = try XCTUnwrap(controller.activeSession?.activeTerminal)
        XCTAssertTrue(wait { quake.isVisible && quake.isOnActiveSpace && quake.firstResponder === shell.terminalView })
        XCTAssertTrue(normal.isOnActiveSpace)
        XCTAssertTrue(quake.styleMask.contains(.nonactivatingPanel))
        XCTAssertTrue(quake.collectionBehavior.contains(.moveToActiveSpace))
        XCTAssertTrue(shell.isRunning)
        host.toggleQuake()
        XCTAssertTrue(wait { !quake.isVisible })
        host.toggleQuake()
        XCTAssertTrue(wait { quake.isVisible && quake.isOnActiveSpace })
        XCTAssertTrue(controller.activeSession?.activeTerminal === shell)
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
        let usesPointer = ProcessInfo.processInfo.environment["TILIX_QUAKE_POINTER_SMOKE"] == "1"
        let screens = NSScreen.screens
        let first = usesPointer ? try XCTUnwrap(preferred) : preferred
        let second = usesPointer ? try XCTUnwrap(screens.first { $0.frame != first?.frame }) : nil
        let originalPointer = usesPointer ? try XCTUnwrap(CGEvent(source: nil)?.location) : nil
        defer {
            if let originalPointer { CGWarpMouseCursorPosition(originalPointer) }
        }
        func movePointer(to screen: NSScreen) throws {
            let main = try XCTUnwrap(screens.first)
            let point = CGPoint(x: screen.frame.midX, y: main.frame.maxY - screen.frame.midY)
            XCTAssertEqual(CGWarpMouseCursorPosition(point), .success)
            XCTAssertTrue(screen.frame.contains(NSEvent.mouseLocation))
        }
        if let preferred {
            settings.quakeActiveMonitor = usesPointer
            settings.quakeSpecificMonitor = try XCTUnwrap(screens.firstIndex { $0.frame == preferred.frame })
        }
        let coordinator = try SingleInstanceCoordinator(namespace: "test", group: nil, baseDirectory: base)
        XCTAssertTrue(try coordinator.claimPrimary())
        let secondary = try SingleInstanceCoordinator(namespace: "test", group: nil, baseDirectory: base)
        let host = MilixApp(profiles: ProfileStore(), settings: settings, coordinator: coordinator)
        host.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        defer { host.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification)) }
        let normal = try XCTUnwrap(host.appWindow)
        if usesPointer, let first { try movePointer(to: first) }
        host.toggleQuake()
        let quake = try XCTUnwrap(host.appWindow)
        let panel = try XCTUnwrap(quake.window as? QuakePanel)
        let terminal = try XCTUnwrap(quake.activeSession?.activeTerminal)
        XCTAssertTrue(panel.isVisible)
        XCTAssertTrue(terminal.isRunning)
        XCTAssertEqual(panel.level, .floating)
        settings.quakeShowOnAllWorkspaces = false
        XCTAssertTrue(panel.collectionBehavior.contains(.moveToActiveSpace))
        settings.quakeShowOnAllWorkspaces = true
        XCTAssertTrue(panel.collectionBehavior.contains(.canJoinAllSpaces))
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
        if let second { try movePointer(to: second) }
        try secondary.forward(quakeCommand)
        XCTAssertTrue(wait { panel.isVisible })
        if let second { XCTAssertEqual(panel.screen?.frame, second.frame) }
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
        var notices: [(String, String, String, TerminalNotificationTarget)] = []
        let controller = AppWindowController(profiles: profiles, settings: settings,
                                              preferredScreen: try AppKitSmokeDisplay.selected(),
                                              postNotification: { notices.append(($0, $1, $2, $3)) },
                                              notificationWindowIsKey: { _ in false })
        let script = #"stty -echo; printf '\033]2;ready\007'; read -r _; printf 'initial output\r\n\033]133;D;17\007'; read -r _; printf '\033]2;metadata-only\007'; read -r _; printf 'output resumed\r\n'; read -r _"#
        let background = controller.createSession(profileID: profileID, workingDirectory: nil,
                                                  command: "/bin/sh -c " + Bookmark.quote(script))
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
        XCTAssertTrue(wait { terminal.titleVariables["title"] == "ready" })
        terminal.perform(.monitorSilence)
        let backgroundInput = try XCTUnwrap(terminal.terminalView as? NSTextInputClient)
        backgroundInput.insertText("\r", replacementRange: NSRange(location: NSNotFound, length: 0))
        XCTAssertTrue(wait { notices.contains { $0.1 == UIStrings.text("Command completed") && $0.2.contains("17") } })
        RunLoop.main.run(until: Date().addingTimeInterval(1.25))
        XCTAssertFalse(notices.contains { $0.0 == terminal.uuid + ".silence" })
        backgroundInput.insertText("\r", replacementRange: NSRange(location: NSNotFound, length: 0))
        XCTAssertTrue(wait { terminal.titleVariables["title"] == "metadata-only" })
        XCTAssertFalse(notices.contains { $0.0 == terminal.uuid + ".silence" })
        backgroundInput.insertText("\r", replacementRange: NSRange(location: NSNotFound, length: 0))
        XCTAssertTrue(wait { notices.contains { $0.0 == terminal.uuid + ".silence" && $0.2.contains("output resumed") } })
        RunLoop.main.run(until: Date().addingTimeInterval(0.35))
        XCTAssertEqual(notices.filter { $0.0 == terminal.uuid + ".silence" }.count, 1)
        let expectedTarget = TerminalNotificationTarget(terminalUUID: terminal.uuid, sessionUUID: background.uuid)
        XCTAssertEqual(notices.first { $0.0 == terminal.uuid + ".silence" }?.3, expectedTarget)
        XCTAssertEqual(notices.first { $0.0 == terminal.uuid + ".completed" && $0.2.contains("17") }?.3, expectedTarget)
    }

    @MainActor
    func testOSC777AndTriggersRouteNotificationsByWindowAndSession() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TILIX_RUN_APPKIT_SMOKE"] == "1")
        _ = NSApplication.shared
        let paths = PathConfiguration.current
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        PathConfiguration.current = PathConfiguration(applicationSupport: folder)
        defer { PathConfiguration.current = paths; try? FileManager.default.removeItem(at: folder) }
        let suite = "Milix.Tests.OSC777." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = AppSettings(defaults: defaults)
        settings.useTabs = true
        settings.notifyOnProcessComplete = false
        settings.triggers = [#"^TRIGGER (.+)$,SendNotification,title=Rule;body=$1"#]
        let profiles = ProfileStore()
        let screen = try AppKitSmokeDisplay.selected()
        var notices: [(id: String, title: String, body: String, target: TerminalNotificationTarget)] = []
        var windowIsKey = true
        let controller = AppWindowController(profiles: profiles, settings: settings, preferredScreen: screen,
                                              postNotification: { notices.append(($0, $1, $2, $3)) },
                                              notificationWindowIsKey: { _ in windowIsKey })
        let program = #"""
        printf '\033]2;ready\a'
        while IFS= read -r message; do
          case "$message" in
            trigger-*) printf 'TRIGGER %s\r\n' "$message" ;;
            completion-*) printf '\033]133;D;23\a' ;;
            *) printf '\033]777;notify;Notice;%s\a' "$message" ;;
          esac
          printf '\033]2;%s\a' "$message"
        done
        """#
        let session = controller.createSession(profileID: profiles.defaultProfileID, workingDirectory: folder.path,
                                               command: "/bin/sh -c " + Bookmark.quote(program), name: "Job")
        controller.launch(createDefaultSession: false)
        let window = try XCTUnwrap(controller.window)
        defer { window.close() }
        try AppKitSmokeDisplay.assertPlacement(window)
        let terminal = try XCTUnwrap(session.activeTerminal)
        let input = try XCTUnwrap(terminal.terminalView as? NSTextInputClient)
        func send(_ message: String) {
            input.insertText(message + "\r", replacementRange: NSRange(location: NSNotFound, length: 0))
            XCTAssertTrue(wait { terminal.titleVariables["title"] == message })
        }
        XCTAssertTrue(wait { terminal.titleVariables["title"] == "ready" })
        settings.notifyOnProcessComplete = true
        send("focused-pane")
        XCTAssertTrue(notices.isEmpty)

        _ = controller.createSession(profileID: profiles.defaultProfileID, workingDirectory: folder.path)
        send("local;body")
        func jobTab(in view: NSView) -> NSButton? {
            if let button = view as? NSButton, button.title.hasPrefix("Job") { return button }
            return view.subviews.lazy.compactMap(jobTab(in:)).first
        }
        let tab = try XCTUnwrap(jobTab(in: controller.tabs))
        XCTAssertEqual(tab.title, "Job (1)")
        XCTAssertTrue(tab.toolTip?.contains("local;body") == true)
        XCTAssertTrue(notices.isEmpty)

        send("trigger-key-window")
        XCTAssertTrue(wait { tab.title == "Job (2)" })
        XCTAssertTrue(tab.toolTip?.contains("trigger-key-window") == true)
        XCTAssertTrue(notices.isEmpty)

        send("completion-key-window")
        XCTAssertTrue(wait { tab.title == "Job (3)" })
        XCTAssertTrue(tab.toolTip?.contains("23") == true)
        XCTAssertTrue(notices.isEmpty)

        windowIsKey = false
        window.orderOut(nil)
        send("inactive-window")
        XCTAssertEqual(tab.title, "Job (4)")
        XCTAssertEqual(notices.count, 1)
        XCTAssertEqual(notices.first?.id, terminal.uuid + ".application")
        XCTAssertEqual(notices.first?.title, "Notice")
        XCTAssertEqual(notices.first?.body, "inactive-window")
        XCTAssertEqual(notices.first?.target, TerminalNotificationTarget(terminalUUID: terminal.uuid, sessionUUID: session.uuid))

        send("trigger-inactive-window")
        XCTAssertTrue(wait { notices.count == 2 })
        XCTAssertEqual(tab.title, "Job (5)")
        XCTAssertEqual(notices.last?.id, terminal.uuid + ".application")
        XCTAssertEqual(notices.last?.title, "Rule")
        XCTAssertEqual(notices.last?.body, "trigger-inactive-window")
        XCTAssertEqual(notices.last?.target, notices.first?.target)

        send("completion-inactive-window")
        XCTAssertTrue(wait { notices.count == 3 })
        XCTAssertEqual(tab.title, "Job (6)")
        XCTAssertEqual(notices.last?.id, terminal.uuid + ".completed")
        XCTAssertTrue(notices.last?.body.contains("23") == true)
        XCTAssertEqual(notices.last?.target, notices.first?.target)

        send("trigger-value=with-equals")
        XCTAssertTrue(wait { notices.count == 4 })
        XCTAssertEqual(tab.title, "Job (7)")
        XCTAssertEqual(notices.last?.title, "Rule")
        XCTAssertEqual(notices.last?.body, "title=Rule;body=trigger-value=with-equals")
    }

    @MainActor
    func testNotificationResponseAndNamedActionsRevealTheOwningWindowAndPane() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TILIX_RUN_APPKIT_SMOKE"] == "1")
        let app = NSApplication.shared
        let paths = PathConfiguration.current
        let base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        PathConfiguration.current = PathConfiguration(applicationSupport: base)
        defer { PathConfiguration.current = paths; try? FileManager.default.removeItem(at: base) }
        let suite = "Milix.Tests.NotificationTarget." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = AppSettings(defaults: defaults)
        let profiles = ProfileStore()
        let gateway = UserNotificationsGateway()
        let coordinator = try SingleInstanceCoordinator(namespace: "test", group: nil, baseDirectory: base)
        let sender = try SingleInstanceCoordinator(namespace: "test", group: nil, baseDirectory: base)
        XCTAssertTrue(try coordinator.claimPrimary())
        let host = MilixApp(profiles: profiles, settings: settings, coordinator: coordinator,
                            preferredScreen: try AppKitSmokeDisplay.selected(), notifications: gateway)
        let previousProvider = app.servicesProvider
        defer { app.servicesProvider = previousProvider }
        host.applicationWillFinishLaunching(Notification(name: NSApplication.willFinishLaunchingNotification))
        host.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        let owner = try XCTUnwrap(host.appWindow)
        let ownerWindow = try XCTUnwrap(owner.window)
        let session = try XCTUnwrap(owner.activeSession)
        let pane = try XCTUnwrap(session.activeTerminal)
        session.addAuto(relativeTo: pane.uuid)
        let sibling = try XCTUnwrap(session.activeTerminal)
        XCTAssertFalse(sibling === pane)
        let otherSession = owner.createSession(profileID: profiles.defaultProfileID, workingDirectory: nil)
        let front = host.createWindow()
        let frontWindow = try XCTUnwrap(front.window)
        defer {
            host.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification))
            frontWindow.close()
            ownerWindow.close()
        }
        let target = TerminalNotificationTarget(terminalUUID: pane.uuid, sessionUUID: session.uuid)
        func frontmost() -> NSWindow? {
            app.orderedWindows.first { $0 === frontWindow || $0 === ownerWindow }
        }
        frontWindow.orderFrontRegardless()
        gateway.handleResponse(actionIdentifier: UNNotificationDismissActionIdentifier, userInfo: target.userInfo)
        gateway.handleResponse(actionIdentifier: UNNotificationDefaultActionIdentifier, userInfo: [:])
        XCTAssertTrue(owner.activeSession === otherSession)
        XCTAssertTrue(wait { frontmost() === frontWindow })

        gateway.handleResponse(actionIdentifier: UNNotificationDefaultActionIdentifier, userInfo: target.userInfo)
        XCTAssertTrue(wait { frontmost() === ownerWindow })
        XCTAssertTrue(owner.activeSession === session)
        XCTAssertTrue(session.activeTerminal === pane)
        XCTAssertTrue(ownerWindow.firstResponder === pane.terminalView)

        owner.activateSession(uuid: otherSession.uuid)
        let closedPane = TerminalNotificationTarget(terminalUUID: UUID().uuidString, sessionUUID: session.uuid)
        gateway.handleResponse(actionIdentifier: UNNotificationDefaultActionIdentifier, userInfo: closedPane.userInfo)
        XCTAssertTrue(owner.activeSession === session)

        session.focus(uuid: sibling.uuid)
        owner.activateSession(uuid: otherSession.uuid)
        try sender.forward(CommandLineParams(arguments: ["--action", "app.activate-session", "--terminalUUID", pane.uuid]))
        XCTAssertTrue(wait { owner.activeSession === session })
        XCTAssertTrue(session.activeTerminal === sibling)
        try sender.forward(CommandLineParams(arguments: ["--action", "app.activate-terminal", "--terminalUUID", pane.uuid]))
        XCTAssertTrue(wait { session.activeTerminal === pane })
        XCTAssertTrue(ownerWindow.firstResponder === pane.terminalView)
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

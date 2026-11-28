import AppKit
import XCTest
@testable import Milix
@testable import MilixCore

final class ApplicationStartupTests: XCTestCase {
    func testImportTilixShortcutsPreservesLinuxControlAndRejectsConflictsBeforeWriting() throws {
        let suite = "Milix.Tests.ShortcutImport." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        var bindings = KeybindingsStore(suiteName: suite)
        let retained = bindings.shortcut(for: "session-save")
        try """
        [/]
        theme-variant='dark'
        [keybindings]
        app-new-session='<Primary><Alt>F12'
        session-name='disabled'
        future-action='<Ctrl>F8'
        """.write(to: url, atomically: true, encoding: .utf8)

        try ShortcutManager.importTilixBindings(from: url, into: &bindings)
        let reloaded = KeybindingsStore(suiteName: suite)
        XCTAssertEqual(reloaded.shortcut(for: "app-new-session"), "<Ctrl><Alt>F12")
        XCTAssertEqual(GTKAccelerator(reloaded.shortcut(for: "app-new-session"))?.modifiers, [.control, .option])
        XCTAssertEqual(reloaded.shortcut(for: "session-name"), "disabled")
        XCTAssertTrue(reloaded.shortcut(for: "future-action").isEmpty)
        XCTAssertEqual(reloaded.shortcut(for: "session-save"), retained)

        try """
        [keybindings]
        app-new-session='<Primary>F12'
        app-new-window='<Ctrl>F12'
        """.write(to: url, atomically: true, encoding: .utf8)
        XCTAssertThrowsError(try ShortcutManager.importTilixBindings(from: url, into: &bindings))
        XCTAssertEqual(bindings.allBindings(), reloaded.allBindings())
        XCTAssertEqual(KeybindingsStore(suiteName: suite).allBindings(), reloaded.allBindings())
    }

    func testCommandLinePreservesCallerDirectoryAndShellArguments() throws {
        let command = try CommandLineParams(arguments: ["-w", "sub/../cwd", "-p", "Work", "-t", "Build",
                                                        "--geometry=90x32-12+30", "-e", "printf '%s' test"], directory: "/tmp")
        XCTAssertEqual(command.workingDirectory, "/tmp/cwd")
        XCTAssertEqual(command.profile, "Work")
        XCTAssertEqual(command.title, "Build")
        XCTAssertEqual(command.geometry?.columns, 90)
        XCTAssertEqual(command.geometry?.x, -12)

        let edge = try CommandLineParams(arguments: ["--geometry=32x10-0-0"])
        let roundTrip = try JSONDecoder().decode(CommandLineParams.self, from: JSONEncoder().encode(edge))
        XCTAssertEqual(roundTrip.geometry?.x, 0)
        XCTAssertTrue(roundTrip.geometry?.alignsRight == true)
        XCTAssertTrue(roundTrip.geometry?.alignsBottom == true)
        let legacy = Data(#"{"columns":32,"rows":10,"x":-8,"y":4}"#.utf8)
        let legacyGeometry = try JSONDecoder().decode(CommandLineParams.Geometry.self, from: legacy)
        XCTAssertTrue(legacyGeometry.alignsRight)
        XCTAssertFalse(legacyGeometry.alignsBottom)
        XCTAssertEqual(command.command, "printf '%s' test")
        let execute = try CommandLineParams(arguments: ["-x", "/bin/echo", "a'b", "", "--profile"])
        XCTAssertEqual(try TerminalCommand.split(try XCTUnwrap(execute.command)), ["/bin/echo", "a'b", "", "--profile"])
        XCTAssertEqual(try CommandLineParams(arguments: ["-s", "one", "--session=two"], directory: "/tmp").sessionFiles,
                       ["/tmp/one", "/tmp/two"])
        XCTAssertThrowsError(try CommandLineParams(arguments: ["-s", "one", "-w", "/tmp"])) {
            XCTAssertEqual(($0 as? CommandLineParams.Invalid)?.exitStatus, 1)
        }
        XCTAssertThrowsError(try CommandLineParams(arguments: ["-q", "--minimize"])) {
            XCTAssertEqual(($0 as? CommandLineParams.Invalid)?.exitStatus, 3)
        }
        let shortCommand = try CommandLineParams(arguments: ["-e", "/bin/printf", "%s", "--profile"])
        XCTAssertEqual(try TerminalCommand.split(try XCTUnwrap(shortCommand.command)), ["/bin/printf", "%s", "--profile"])
        XCTAssertThrowsError(try CommandLineParams(arguments: ["--geometry=0x40"]))
        XCTAssertEqual(try CommandLineParams(arguments: ["--action", "terminal.read-only", "--terminalUUID=abc"]).terminalUUID, "abc")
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
        var received: [CommandLineParams] = []
        primary.processPendingRequests { received.append($0); return .init() }
        XCTAssertEqual(received, [params])
        primary.processPendingRequests { received.append($0); return .init() }
        XCTAssertEqual(received, [params])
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
    func testGeometryNegativeZeroAnchorsToRightAndBottomEdges() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TILIX_RUN_APPKIT_SMOKE"] == "1")
        _ = NSApplication.shared
        let profiles = ProfileStore()
        let suite = "Milix.GeometryEdges." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let screen = try XCTUnwrap(AppKitSmokeDisplay.selected() ?? NSScreen.main)
        let controller = AppWindowController(profiles: profiles, settings: AppSettings(defaults: defaults),
                                             preferredScreen: screen)
        let window = try XCTUnwrap(controller.window)
        defer { window.close() }
        _ = controller.createSession(profileID: profiles.defaultProfileID, workingDirectory: nil)
        controller.applyWindowOptions(try CommandLineParams(arguments: ["--geometry=32x10-0-0"]))
        let area = screen.visibleFrame
        XCTAssertEqual(window.frame.maxX, area.maxX, accuracy: 1)
        XCTAssertEqual(window.frame.minY, area.minY, accuracy: 1)

        controller.applyWindowOptions(try CommandLineParams(arguments: ["--geometry=32x10+0+0"]))
        XCTAssertEqual(window.frame.minX, area.minX, accuracy: 1)
        XCTAssertEqual(window.frame.maxY, area.maxY, accuracy: 1)
    }

    @MainActor
    func testQuitConfirmationChecksVisibleAndHiddenWindows() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TILIX_RUN_APPKIT_SMOKE"] == "1")
        _ = NSApplication.shared
        let base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let previous = PathConfiguration.current
        PathConfiguration.current = PathConfiguration(applicationSupport: base)
        let suite = "Milix.QuitConfirmation." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer {
            defaults.removePersistentDomain(forName: suite)
            PathConfiguration.current = previous
            try? FileManager.default.removeItem(at: base)
        }
        let settings = AppSettings(defaults: defaults)
        settings.promptOnClose = true
        settings.promptOnCloseProcess = false
        let profiles = ProfileStore()
        let host = MilixApp(profiles: profiles, settings: settings, preferredScreen: try AppKitSmokeDisplay.selected())
        host.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        defer { host.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification)) }
        let background = try XCTUnwrap(host.appWindow)
        let backgroundWindow = try XCTUnwrap(background.window)
        defer { backgroundWindow.close() }
        _ = background.createSession(profileID: profiles.defaultProfileID, workingDirectory: base.path)
        let foreground = host.createWindow()
        let foregroundWindow = try XCTUnwrap(foreground.window)
        defer { foregroundWindow.close() }
        try AppKitSmokeDisplay.assertPlacement(backgroundWindow)
        try AppKitSmokeDisplay.assertPlacement(foregroundWindow)
        XCTAssertTrue(host.appWindow === foreground)

        let rejected = expectation(description: "Cancel quit")
        XCTAssertTrue(host.confirmQuit { allowed in
            XCTAssertFalse(allowed)
            rejected.fulfill()
        })
        XCTAssertNil(foregroundWindow.attachedSheet)
        let sheet = try XCTUnwrap(backgroundWindow.attachedSheet)
        backgroundWindow.endSheet(sheet, returnCode: .alertFirstButtonReturn)
        wait(for: [rejected], timeout: 2)
        XCTAssertTrue(backgroundWindow.isVisible)
        XCTAssertTrue(foregroundWindow.isVisible)

        backgroundWindow.orderOut(nil)
        XCTAssertFalse(backgroundWindow.isVisible)
        let rejectedFromVisibleWindow = expectation(description: "Cancel quit with hidden session window")
        XCTAssertTrue(host.confirmQuit { allowed in
            XCTAssertFalse(allowed)
            rejectedFromVisibleWindow.fulfill()
        })
        XCTAssertNil(backgroundWindow.attachedSheet)
        let visibleSheet = try XCTUnwrap(foregroundWindow.attachedSheet)
        foregroundWindow.endSheet(visibleSheet, returnCode: .alertFirstButtonReturn)
        wait(for: [rejectedFromVisibleWindow], timeout: 2)
        XCTAssertFalse(backgroundWindow.isVisible)
        XCTAssertTrue(foregroundWindow.isVisible)
    }

    @MainActor
    func testRemoteActionFindsInactiveTerminalWithoutRaisingItsWindow() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TILIX_RUN_APPKIT_SMOKE"] == "1")
        let base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let previous = PathConfiguration.current
        PathConfiguration.current = PathConfiguration(applicationSupport: base)
        let suite = "Milix.RemoteAction." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer {
            defaults.removePersistentDomain(forName: suite)
            PathConfiguration.current = previous
            try? FileManager.default.removeItem(at: base)
        }
        let primary = try SingleInstanceCoordinator(namespace: "test", group: nil, baseDirectory: base)
        let secondary = try SingleInstanceCoordinator(namespace: "test", group: nil, baseDirectory: base)
        XCTAssertTrue(try primary.claimPrimary())
        XCTAssertFalse(try secondary.claimPrimary())
        let settings = AppSettings(defaults: defaults)
        settings.newInstanceMode = .newWindow
        let profiles = ProfileStore()
        let app = NSApplication.shared
        let host = MilixApp(profiles: profiles, settings: settings, coordinator: primary,
                            preferredScreen: try AppKitSmokeDisplay.selected())
        host.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        let background = try XCTUnwrap(host.appWindow)
        let targetSession = try XCTUnwrap(background.activeSession)
        let target = try XCTUnwrap(targetSession.activeTerminal)
        targetSession.addAuto(relativeTo: target.uuid)
        let otherPane = try XCTUnwrap(targetSession.activeTerminal)
        let visibleSession = background.createSession(profileID: profiles.defaultProfileID, workingDirectory: nil)
        let foreground = host.createWindow()
        defer {
            host.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification))
            background.window?.close()
            foreground.window?.close()
        }
        let backgroundWindow = try XCTUnwrap(background.window)
        let foregroundWindow = try XCTUnwrap(foreground.window)
        let foregroundTerminal = try XCTUnwrap(foreground.activeSession?.activeTerminal)
        let initialCount = background.sessions.count
        func waitFor(_ condition: () -> Bool) -> Bool {
            let deadline = Date().addingTimeInterval(3)
            while !condition(), Date() < deadline {
                RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02))
            }
            return condition()
        }
        foregroundWindow.orderFrontRegardless()
        func frontWindow() -> NSWindow? {
            app.orderedWindows.first { $0 === foregroundWindow || $0 === backgroundWindow }
        }
        XCTAssertTrue(waitFor { frontWindow() === foregroundWindow })

        func send(_ action: String, to uuid: String, focus: Bool = false) throws {
            let arguments = ["--action", action, "--terminal-uuid", uuid] + (focus ? ["--focus-window"] : [])
            try secondary.forward(CommandLineParams(arguments: arguments))
        }
        try send("terminal.read-only", to: target.uuid)
        XCTAssertTrue(waitFor { target.isReadOnly })
        XCTAssertTrue(frontWindow() === foregroundWindow)
        XCTAssertTrue(background.activeSession === visibleSession)
        XCTAssertTrue(targetSession.activeTerminal === otherPane)
        XCTAssertFalse(otherPane.isReadOnly)
        XCTAssertFalse(foregroundTerminal.isReadOnly)

        try send("terminal-read-only", to: UUID().uuidString, focus: true)
        try send("session.synchronize-input", to: target.uuid)
        XCTAssertTrue(waitFor { targetSession.synchronizeInput })
        XCTAssertTrue(frontWindow() === foregroundWindow)
        XCTAssertFalse(visibleSession.synchronizeInput)
        XCTAssertFalse(foregroundTerminal.isReadOnly)
        try send("terminal-read-only", to: target.uuid, focus: true)
        XCTAssertTrue(waitFor { !target.isReadOnly && frontWindow() === backgroundWindow })
        XCTAssertTrue(background.activeSession === visibleSession)
        XCTAssertEqual(background.sessions.count, initialCount)
    }

    @MainActor
    func testNewWindowAndSessionInheritPanelAndHonorCLIOverrides() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TILIX_RUN_APPKIT_SMOKE"] == "1")
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let inheritedDirectory = folder.appendingPathComponent("source panel").path
        let explicitDirectory = folder.appendingPathComponent("CLI directory").path
        for path in [inheritedDirectory, explicitDirectory] {
            try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
        }
        let previous = PathConfiguration.current
        PathConfiguration.current = PathConfiguration(applicationSupport: folder)
        let suite = "Milix.NewSession." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer {
            defaults.removePersistentDomain(forName: suite)
            PathConfiguration.current = previous
            try? FileManager.default.removeItem(at: folder)
        }
        let primary = try SingleInstanceCoordinator(namespace: "test", group: nil, baseDirectory: folder)
        let secondary = try SingleInstanceCoordinator(namespace: "test", group: nil, baseDirectory: folder)
        XCTAssertTrue(try primary.claimPrimary())
        let settings = AppSettings(defaults: defaults)
        let profiles = ProfileStore()
        let inheritedProfile = profiles.createProfile(name: "Panel profile")
        let explicitProfile = profiles.createProfile(name: "CLI profile")
        let startup = try CommandLineParams(arguments: ["--profile", inheritedProfile.name, "-w", explicitDirectory])
        _ = NSApplication.shared
        let host = MilixApp(profiles: profiles, settings: settings, startup: startup, coordinator: primary,
                            preferredScreen: try AppKitSmokeDisplay.selected())
        host.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        let original = try XCTUnwrap(host.appWindow)
        var windows = [original]
        defer {
            host.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification))
            for controller in windows.reversed() { controller.window?.close() }
        }

        func checkPanel(in controller: AppWindowController, profile: String, directory: String,
                        file: StaticString = #filePath, line: UInt = #line) {
            let panel = controller.activeSession?.activeTerminal
            XCTAssertEqual(panel?.profileID, profile, file: file, line: line)
            let actual = panel?.localWorkingDirectory.map { URL(fileURLWithPath: $0).resolvingSymlinksInPath() }
            XCTAssertEqual(actual, URL(fileURLWithPath: directory).resolvingSymlinksInPath(), file: file, line: line)
            XCTAssertTrue(panel?.isRunning == true, file: file, line: line)
        }

        func waitFor(_ condition: () -> Bool) -> Bool {
            let deadline = Date().addingTimeInterval(3)
            while !condition(), Date() < deadline {
                RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02))
            }
            return condition()
        }
        let source = try XCTUnwrap(original.activeSession?.activeTerminal)
        let input = try XCTUnwrap(source.terminalView as? NSTextInputClient)
        let update = "cd " + Bookmark.quote(inheritedDirectory) + "; printf '\\033]7;%s\\007' "
            + Bookmark.quote(URL(fileURLWithPath: inheritedDirectory).absoluteString)
        input.insertText(update + "\r", replacementRange: NSRange(location: NSNotFound, length: 0))
        XCTAssertTrue(waitFor { source.currentDirectory == inheritedDirectory })

        XCTAssertTrue(original.performAction("app-new-window"))
        let inheritedWindow = try XCTUnwrap(host.appWindow)
        XCTAssertFalse(inheritedWindow === original)
        windows.append(inheritedWindow)
        checkPanel(in: inheritedWindow, profile: inheritedProfile.id, directory: inheritedDirectory)
        let priorSession = inheritedWindow.activeSession
        XCTAssertTrue(inheritedWindow.performAction("win-new-session"))
        XCTAssertFalse(inheritedWindow.activeSession === priorSession)
        checkPanel(in: inheritedWindow, profile: inheritedProfile.id, directory: inheritedDirectory)

        func descendants(_ view: NSView) -> [NSView] {
            [view] + view.subviews.flatMap(descendants)
        }

        settings.promptOnNewSession = true
        XCTAssertTrue(inheritedWindow.performAction("win-new-session"))
        let sheet = try XCTUnwrap(inheritedWindow.window?.attachedSheet)
        let controls = descendants(try XCTUnwrap(sheet.contentView))
        let name = try XCTUnwrap(controls.compactMap { $0 as? NSTextField }.first(where: \.isEditable))
        let picker = try XCTUnwrap(controls.compactMap { $0 as? NSPopUpButton }.first)
        XCTAssertEqual(picker.titleOfSelectedItem, inheritedProfile.name)
        name.stringValue = "Build logs"
        let create = try XCTUnwrap(sheet.defaultButtonCell?.controlView as? NSButton)
        create.performClick(nil)
        XCTAssertTrue(waitFor { inheritedWindow.activeSession?.name == "Build logs" })
        checkPanel(in: inheritedWindow, profile: inheritedProfile.id, directory: inheritedDirectory)

        settings.newInstanceMode = .newSession
        let override = ["--profile", explicitProfile.name, "--working-directory", explicitDirectory]
        try secondary.forward(CommandLineParams(arguments: override))
        XCTAssertTrue(waitFor { inheritedWindow.activeSession?.activeTerminal?.profileID == explicitProfile.id })
        checkPanel(in: inheritedWindow, profile: explicitProfile.id, directory: explicitDirectory)
        XCTAssertNil(inheritedWindow.window?.attachedSheet)

        let beforeFallback = inheritedWindow.activeSession
        let absent = folder.appendingPathComponent("missing CLI directory").path
        try secondary.forward(CommandLineParams(arguments: ["--working-directory", absent, "--title", "Fallback"]))
        XCTAssertTrue(waitFor {
            inheritedWindow.activeSession !== beforeFallback
                && inheritedWindow.activeSession?.activeTerminal?.isRunning == true
        })
        checkPanel(in: inheritedWindow, profile: explicitProfile.id, directory: explicitDirectory)

        let target = try XCTUnwrap(original.activeSession?.activeTerminal)
        try secondary.forward(CommandLineParams(arguments: [
            "--action", "app-new-window", "--terminalUUID", target.uuid,
            "--profile", explicitProfile.id,
        ]))
        XCTAssertTrue(waitFor { host.appWindow !== inheritedWindow && host.appWindow !== original })
        let actionWindow = try XCTUnwrap(host.appWindow)
        windows.append(actionWindow)
        checkPanel(in: actionWindow, profile: explicitProfile.id, directory: inheritedDirectory)

        settings.newInstanceMode = .newWindow
        try secondary.forward(CommandLineParams(arguments: ["-w", explicitDirectory]))
        XCTAssertTrue(waitFor { host.appWindow !== actionWindow })
        let cliWindow = try XCTUnwrap(host.appWindow)
        windows.append(cliWindow)
        checkPanel(in: cliWindow, profile: explicitProfile.id, directory: explicitDirectory)

        settings.promptOnNewSession = false
        let count = original.sessions.count
        try secondary.forward(CommandLineParams(arguments: [
            "--action", "app-new-session", "--terminalUUID", target.uuid, "-w", explicitDirectory,
        ]))
        XCTAssertTrue(waitFor { original.sessions.count == count + 1 })
        checkPanel(in: original, profile: inheritedProfile.id, directory: explicitDirectory)
    }

    @MainActor
    func testRemoteActionRepliesAndAppliesSplitOverrides() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TILIX_RUN_APPKIT_SMOKE"] == "1")
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let previous = PathConfiguration.current
        PathConfiguration.current = PathConfiguration(applicationSupport: folder)
        defer { PathConfiguration.current = previous; try? FileManager.default.removeItem(at: folder) }
        let suite = "Milix.RemoteActionReply." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let primary = try SingleInstanceCoordinator(namespace: "test", group: nil, baseDirectory: folder)
        XCTAssertTrue(try primary.claimPrimary())
        let profiles = ProfileStore()
        let custom = profiles.createProfile(name: "Split target")
        _ = NSApplication.shared
        let host = MilixApp(profiles: profiles, settings: AppSettings(defaults: defaults), coordinator: primary,
                            preferredScreen: try AppKitSmokeDisplay.selected())
        host.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        let window = try XCTUnwrap(host.appWindow)
        defer {
            host.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification))
            window.window?.close()
        }
        let session = try XCTUnwrap(window.activeSession)
        let source = try XCTUnwrap(session.activeTerminal)
        let marker = folder.appendingPathComponent("split-cwd")
        let command = "/bin/sh -c " + Bookmark.quote("pwd -P > " + Bookmark.quote(marker.path) + "; read wait")

        func request(_ arguments: [String], status: Int32, diagnostic: String? = nil,
                     directory: String = "/") throws {
            let parameters = try CommandLineParams(arguments: arguments, directory: directory)
            let done = expectation(description: arguments.joined(separator: " "))
            DispatchQueue.global().async {
                defer { done.fulfill() }
                do {
                    let secondary = try SingleInstanceCoordinator(namespace: "test", group: nil, baseDirectory: folder)
                    let reply = try secondary.forwardAndWait(parameters, timeout: 3)
                    XCTAssertEqual(reply.status, status)
                    if let diagnostic { XCTAssertTrue(reply.diagnostic?.contains(diagnostic) == true) }
                    else { XCTAssertNil(reply.diagnostic) }
                } catch {
                    XCTFail("IPC request failed: \(error)")
                }
            }
            wait(for: [done], timeout: 4)
        }

        try request(["--action", "terminal.unknown", "--terminalUUID", source.uuid], status: 1, diagnostic: "terminal.unknown")
        let missing = UUID().uuidString
        try request(["--action", "terminal.read-only", "--terminalUUID", missing], status: 1, diagnostic: missing)
        try request(["--action", "session.add-down", "--terminalUUID", source.uuid, "--profile", "unknown"], status: 1,
                    diagnostic: "session.add-down")
        XCTAssertEqual(session.terminalUUIDs().count, 1)

        try request(["--action", "session.add-right", "--terminalUUID", source.uuid, "--profile", custom.name,
                     "-w", folder.path, "--title", "Named split", "--command", command], status: 0)
        let split = try XCTUnwrap(session.activeTerminal)
        XCTAssertEqual(split.profileID, custom.id)
        XCTAssertEqual(split.overrideTitle, "Named split")
        XCTAssertEqual(split.overrideCommand, command)
        XCTAssertEqual(session.terminalUUIDs().count, 2)
        let deadline = Date().addingTimeInterval(3)
        while (try? Data(contentsOf: marker).isEmpty) != false && Date() < deadline {
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02))
        }
        let cwd = try String(contentsOf: marker, encoding: .utf8).trimmingCharacters(in: .newlines)
        XCTAssertEqual(URL(fileURLWithPath: cwd).resolvingSymlinksInPath().path, folder.resolvingSymlinksInPath().path)

        try request(["--action", "session.add-auto", "--terminalUUID", source.uuid], status: 0, directory: folder.path)
        XCTAssertEqual(session.terminalUUIDs().count, 3)
        let inherited = try XCTUnwrap(session.activeTerminal?.localWorkingDirectory)
        XCTAssertEqual(URL(fileURLWithPath: inherited).resolvingSymlinksInPath().path,
                       folder.resolvingSymlinksInPath().path)
    }

    @MainActor
    func testF10MenuAcceleratorIsIndependentOfTerminalShortcuts() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TILIX_RUN_APPKIT_SMOKE"] == "1")
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let previous = PathConfiguration.current
        PathConfiguration.current = PathConfiguration(applicationSupport: folder)
        defer { PathConfiguration.current = previous; try? FileManager.default.removeItem(at: folder) }
        let suite = "Milix.MenuAccelerator." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let app = NSApplication.shared
        let previousMenu = app.mainMenu
        let previousWindowsMenu = app.windowsMenu
        defer { app.mainMenu = previousMenu; app.windowsMenu = previousWindowsMenu }
        let settings = AppSettings(defaults: defaults)
        let profiles = ProfileStore()
        let controller = AppWindowController(profiles: profiles, settings: settings,
                                             preferredScreen: try AppKitSmokeDisplay.selected())
        controller.installMainMenu()
        controller.launch()
        let window = try XCTUnwrap(controller.window)
        let terminal = try XCTUnwrap(controller.activeSession?.activeTerminal)
        defer { window.close() }

        let router = ActionRouter(window: controller)
        var presented: NSMenu?
        var count = 0
        let manager = ShortcutManager(settings: settings, profiles: profiles, bindings: { KeybindingsStore(suiteName: suite) },
                                      openMenu: { source in
            XCTAssertTrue(source === controller)
            guard let main = app.mainMenu else { return false }
            presented = MainMenuBuilder.keyboardMenu(from: main)
            count += 1
            return true
        }) { router }

        func f10(_ flags: NSEvent.ModifierFlags = [], repeating: Bool = false) throws -> NSEvent {
            let key = String(try XCTUnwrap(UnicodeScalar(0xF70D)))
            return try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
                                                 timestamp: 0, windowNumber: window.windowNumber, context: nil,
                                                 characters: key, charactersIgnoringModifiers: key,
                                                 isARepeat: repeating, keyCode: 109))
        }

        settings.menuAcceleratorEnabled = false
        settings.acceleratorsEnabled = false
        XCTAssertFalse(manager.handle(try f10()))
        settings.menuAcceleratorEnabled = true
        XCTAssertTrue(manager.handle(try f10()))
        XCTAssertTrue(manager.handle(try f10(repeating: true)))
        XCTAssertFalse(manager.handle(try f10(.shift)))
        XCTAssertEqual(count, 1)
        let file = try XCTUnwrap(presented?.item(withTitle: UIStrings.text("File"))?.submenu)
        XCTAssertTrue(file.item(withTitle: UIStrings.text("New Window"))?.target === controller)

        settings.menuAcceleratorEnabled = false
        settings.acceleratorsEnabled = true
        var bindings = KeybindingsStore(suiteName: suite)
        bindings.setShortcut("F10", for: "terminal-read-only")
        manager.reload()
        XCTAssertTrue(manager.handle(try f10()))
        XCTAssertTrue(terminal.isReadOnly)
        XCTAssertEqual(count, 1)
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
        XCTAssertTrue(window.activeSession === second)
        XCTAssertTrue(try send("win-switch-to-session-1"))
        XCTAssertTrue(window.activeSession === first)
        XCTAssertTrue(try send("win-switch-to-next-session"))
        XCTAssertTrue(window.activeSession === second)
        XCTAssertTrue(try send("win-switch-to-previous-session"))
        XCTAssertTrue(window.activeSession === first)
        for id in ["session-add-right", "session-add-down", "session-add-auto"] {
            XCTAssertTrue(try send(id), id)
        }
        XCTAssertEqual(first.terminalUUIDs().count, 4)
        let lastPane = try XCTUnwrap(first.activeTerminal)
        XCTAssertTrue(try send("session-switch-to-terminal-0"))
        XCTAssertTrue(first.activeTerminal === lastPane)
        XCTAssertTrue(try send("session-switch-to-terminal-1"))
        XCTAssertEqual(first.activeTerminal?.uuid, first.terminalUUIDs().first)
        for id in [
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
        for _ in 5..<10 {
            let largest = first.layoutView.paneFrames.max {
                $0.value.width * $0.value.height < $1.value.width * $1.value.height
            }
            first.addAuto(relativeTo: try XCTUnwrap(largest).key)
        }
        XCTAssertTrue(try send("session-switch-to-terminal-1"))
        XCTAssertEqual(first.activeTerminal?.uuid, first.terminalUUIDs()[0])
        XCTAssertTrue(try send("session-switch-to-terminal-0"))
        XCTAssertEqual(first.activeTerminal?.uuid, first.terminalUUIDs()[9])

        for _ in 2..<10 {
            _ = window.createSession(profileID: profiles.defaultProfileID, workingDirectory: nil)
        }
        XCTAssertTrue(try send("win-switch-to-session-1"))
        XCTAssertTrue(window.activeSession === first)
        XCTAssertTrue(try send("win-switch-to-session-0"))
        XCTAssertTrue(window.activeSession === window.sessions[9])
        settings.acceleratorsEnabled = false
        XCTAssertFalse(manager.handle(reboundEvent))
        XCTAssertEqual(first.terminalUUIDs().count, 10)
    }
}

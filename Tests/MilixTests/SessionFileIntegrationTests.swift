import AppKit
import SwiftTerm
import XCTest
@testable import Milix
@testable import MilixCore

final class SessionFileIntegrationTests: XCTestCase {
    func testFixtureAndRecentFilesAreUpdatedOnlyAfterSuccess() throws {
        let suite = "Milix.Tests.SessionFiles." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let service = SessionFileService(settings: AppSettings(defaults: defaults))
        let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Fixtures/sample-session.json")
        let imported = try service.load(from: fixture)
        XCTAssertEqual(imported.name, "Linux Tilix export")
        XCTAssertEqual(imported.root.terminalUUIDs.count, 2)
        XCTAssertTrue(service.recentFiles.isEmpty)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let output = folder.appendingPathComponent("roundtrip.json")
        defer { try? FileManager.default.removeItem(at: folder) }
        XCTAssertThrowsError(try service.save(imported, to: output))
        XCTAssertTrue(service.recentFiles.isEmpty)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try service.save(imported, to: output)
        XCTAssertEqual(try service.load(from: output), imported)
        service.remember(fixture)
        service.remember(output)
        XCTAssertEqual(service.recentFiles.map(\.lastPathComponent), ["roundtrip.json", "sample-session.json"])
        service.clearRecent()
        XCTAssertTrue(service.recentFiles.isEmpty)
    }

    @MainActor
    func testDocumentOpenEventsLoadSessionOnStartupAndReuseExistingTab() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TILIX_RUN_APPKIT_SMOKE"] == "1")
        let app = NSApplication.shared
        let paths = PathConfiguration.current
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        PathConfiguration.current = PathConfiguration(applicationSupport: folder)
        let suite = "Milix.Tests.DocumentOpen." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer {
            defaults.removePersistentDomain(forName: suite)
            PathConfiguration.current = paths
            try? FileManager.default.removeItem(at: folder)
        }
        let settings = AppSettings(defaults: defaults)
        settings.newInstanceMode = .newSession
        let host = MilixApp(profiles: ProfileStore(), settings: settings, preferredScreen: try AppKitSmokeDisplay.selected())
        let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Fixtures/sample-session.json")
        let file = folder.appendingPathComponent("Finder Session.tilix")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var imported = try SessionFileService(settings: settings).load(from: fixture)
        imported.width = 660
        imported.height = 390
        let missingPane = try XCTUnwrap(imported.root.terminalUUIDs.last)
        imported.terminals[missingPane]?.width = 100_000
        imported.terminals[missingPane]?.height = 100_000
        imported.terminals[missingPane]?.directory = folder.appendingPathComponent("Missing Linux CWD").path
        try SessionFileService(settings: settings).save(imported, to: file)
        host.application(app, open: [file])
        XCTAssertNil(host.appWindow)
        host.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        defer { host.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification)) }
        let controller = try XCTUnwrap(host.appWindow)
        let window = try XCTUnwrap(controller.window)
        defer { window.close() }
        try AppKitSmokeDisplay.assertPlacement(window)
        let session = try XCTUnwrap(controller.activeSession)
        XCTAssertEqual(controller.sessions.count, 1)
        XCTAssertEqual(session.fileURL, file.standardizedFileURL)
        XCTAssertEqual(session.view.bounds.width, 660, accuracy: 1)
        XCTAssertEqual(session.view.bounds.height, 390, accuracy: 1)
        let initialWindowSize = window.frame.size
        XCTAssertEqual(session.terminalUUIDs().count, 2)
        XCTAssertTrue(session.activeTerminal?.isRunning == true)
        let restored = try XCTUnwrap(session.terminal(uuid: missingPane))
        XCTAssertTrue(restored.isRunning)
        XCTAssertLessThanOrEqual(restored.view.bounds.width, session.view.bounds.width)
        XCTAssertLessThanOrEqual(restored.view.bounds.height, session.view.bounds.height)
        let savedLayout = try XCTUnwrap(session.serialize())
        XCTAssertEqual(savedLayout.root, imported.root)
        XCTAssertEqual(savedLayout.terminals[missingPane]?.width, Int(restored.view.bounds.width))
        XCTAssertEqual(savedLayout.terminals[missingPane]?.height, Int(restored.view.bounds.height))
        XCTAssertEqual(restored.localWorkingDirectory, FileManager.default.homeDirectoryForCurrentUser.path)

        host.application(app, open: [fixture, file])
        XCTAssertEqual(controller.sessions.count, 2)
        XCTAssertTrue(controller.activeSession === session)
        XCTAssertEqual(window.frame.size, initialWindowSize)
        let service = SessionFileService(settings: settings)
        XCTAssertEqual(service.recentFiles.first, file.standardizedFileURL)

        let missing = folder.appendingPathComponent("Missing Session.tilix").standardizedFileURL
        service.remember(missing)
        let recentMenu = controller.recentSessionsMenu()
        let missingItem = try XCTUnwrap(recentMenu.items.first { $0.representedObject as? URL == missing })
        XCTAssertTrue(app.sendAction(try XCTUnwrap(missingItem.action), to: missingItem.target, from: missingItem))
        XCTAssertFalse(service.recentFiles.contains(missing))
        XCTAssertEqual(service.recentFiles.first, file.standardizedFileURL)
        XCTAssertEqual(controller.sessions.count, 2)
        if let sheet = window.attachedSheet { window.endSheet(sheet) }

        let geometryWindow = AppWindowController(profiles: ProfileStore(), settings: settings,
                                                 preferredScreen: try AppKitSmokeDisplay.selected())
        defer { geometryWindow.window?.close() }
        let leaf = try XCTUnwrap(imported.root.terminalUUIDs.first)
        imported.root = .leaf(terminalUUID: leaf)
        imported.terminals = [leaf: try XCTUnwrap(imported.terminals[leaf])]
        try geometryWindow.openSession(imported)
        geometryWindow.launch(createDefaultSession: false, options: try CommandLineParams(arguments: ["--geometry=32x10"]))
        let terminal = try XCTUnwrap(geometryWindow.activeSession?.activeTerminal)
        XCTAssertEqual(terminal.titleVariables["columns"], "32")
        XCTAssertEqual(terminal.titleVariables["rows"], "10")

        let screen = try XCTUnwrap(AppKitSmokeDisplay.selected() ?? NSScreen.main)
        for dimension in [1, 100_000] {
            imported.width = dimension
            imported.height = dimension
            let bounded = AppWindowController(profiles: ProfileStore(), settings: settings, preferredScreen: screen)
            let boundedWindow = try XCTUnwrap(bounded.window)
            defer { boundedWindow.close() }
            let minimum = boundedWindow.minSize
            try bounded.openSession(imported)
            bounded.launch(createDefaultSession: false)
            XCTAssertEqual(boundedWindow.minSize, minimum)
            XCTAssertGreaterThanOrEqual(boundedWindow.frame.width, minimum.width)
            XCTAssertGreaterThanOrEqual(boundedWindow.frame.height, minimum.height)
            XCTAssertTrue(screen.visibleFrame.contains(boundedWindow.frame))
            if dimension == 100_000 {
                XCTAssertEqual(boundedWindow.frame.width, screen.visibleFrame.width, accuracy: 1)
                XCTAssertEqual(boundedWindow.frame.height, screen.visibleFrame.height, accuracy: 1)
            }
        }

        let batch = AppWindowController(profiles: ProfileStore(), settings: settings, preferredScreen: screen)
        defer { batch.window?.close() }
        imported.width = 720
        imported.height = 415
        try batch.openSession(imported)
        imported.width = 560
        imported.height = 300
        try batch.openSession(imported)
        batch.launch(createDefaultSession: false)
        let lastSession = try XCTUnwrap(batch.sessions.last)
        XCTAssertEqual(batch.sessions.count, 2)
        XCTAssertTrue(batch.activeSession === lastSession)
        XCTAssertEqual(lastSession.view.bounds.width, 720, accuracy: 1)
        XCTAssertEqual(lastSession.view.bounds.height, 415, accuracy: 1)
    }

    @MainActor
    func testFinderDirectoryServiceOpensLivePTYAtSelectedFolder() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TILIX_RUN_APPKIT_SMOKE"] == "1")
        let app = NSApplication.shared
        let paths = PathConfiguration.current
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let selected = folder.appendingPathComponent("Folder with spaces", isDirectory: true)
        try FileManager.default.createDirectory(at: selected, withIntermediateDirectories: true)
        PathConfiguration.current = PathConfiguration(applicationSupport: folder)
        let suite = "Milix.Tests.FinderDirectory." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer {
            defaults.removePersistentDomain(forName: suite)
            PathConfiguration.current = paths
            try? FileManager.default.removeItem(at: folder)
        }
        let settings = AppSettings(defaults: defaults)
        settings.newInstanceMode = .newSession
        let host = MilixApp(profiles: ProfileStore(), settings: settings, preferredScreen: try AppKitSmokeDisplay.selected())
        let previousProvider = app.servicesProvider
        defer { app.servicesProvider = previousProvider }
        host.applicationWillFinishLaunching(Notification(name: NSApplication.willFinishLaunchingNotification))
        let provider = try XCTUnwrap(app.servicesProvider as? FinderDirectoryService)
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        XCTAssertTrue(board.writeObjects([selected as NSURL, selected as NSURL]))
        var error: NSString?
        provider.open(board, userData: nil, error: &error)
        XCTAssertNil(error)
        XCTAssertNil(host.appWindow)
        host.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        defer { host.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification)) }
        let controller = try XCTUnwrap(host.appWindow)
        let window = try XCTUnwrap(controller.window)
        defer { window.close() }
        try AppKitSmokeDisplay.assertPlacement(window)
        XCTAssertEqual(controller.sessions.count, 1)
        let terminal = try XCTUnwrap(controller.activeSession?.activeTerminal)
        XCTAssertTrue(terminal.isRunning)

        let input = try XCTUnwrap(terminal.terminalView as? NSTextInputClient)
        let marker = folder.appendingPathComponent("result")
        input.insertText("pwd -P > '" + marker.path + "'\r", replacementRange: NSRange(location: NSNotFound, length: 0))
        let deadline = Date().addingTimeInterval(4)
        while Date() < deadline && !FileManager.default.fileExists(atPath: marker.path) {
            RunLoop.main.run(until: Date().addingTimeInterval(0.03))
        }
        let cwd = try String(contentsOf: marker, encoding: .utf8).trimmingCharacters(in: .newlines)
        XCTAssertEqual(URL(fileURLWithPath: cwd).resolvingSymlinksInPath().path, selected.resolvingSymlinksInPath().path)

        board.clearContents()
        XCTAssertTrue(board.writeObjects([marker as NSURL]))
        provider.open(board, userData: nil, error: &error)
        XCTAssertNotNil(error)
        XCTAssertEqual(controller.sessions.count, 1)
        board.clearContents()
        XCTAssertTrue(board.writeObjects([folder as NSURL]))
        provider.open(board, userData: nil, error: nil)
        XCTAssertEqual(controller.sessions.count, 2)
        let active = try XCTUnwrap(controller.activeSession)
        XCTAssertEqual(active.activeTerminal?.localWorkingDirectory, folder.path)

        settings.newInstanceMode = .splitRight
        board.clearContents()
        XCTAssertTrue(board.writeObjects([selected as NSURL]))
        provider.open(board, userData: nil, error: nil)
        XCTAssertEqual(controller.sessions.count, 2)
        XCTAssertEqual(active.terminalUUIDs().count, 2)
        XCTAssertEqual(active.activeTerminal?.localWorkingDirectory, selected.path)

        settings.newInstanceMode = .focusWindow
        let split = try XCTUnwrap(active.activeTerminal)
        provider.open(board, userData: nil, error: nil)
        XCTAssertEqual(controller.sessions.count, 2)
        XCTAssertEqual(active.terminalUUIDs().count, 2)
        XCTAssertTrue(active.activeTerminal === split)

        settings.newInstanceMode = .newWindow
        provider.open(board, userData: nil, error: nil)
        let newWindow = try XCTUnwrap(host.appWindow)
        defer { newWindow.window?.close() }
        XCTAssertFalse(newWindow === controller)
        XCTAssertEqual(newWindow.activeSession?.activeTerminal?.localWorkingDirectory, selected.path)
    }

    func testTabInsertionSlotAdjustsForRemovingSource() {
        XCTAssertEqual(SessionDragCoordinator.reorderedIndex(from: 0, before: 3, count: 3), 2)
        XCTAssertEqual(SessionDragCoordinator.reorderedIndex(from: 2, before: 0, count: 3), 0)
        XCTAssertEqual(SessionDragCoordinator.reorderedIndex(from: 1, before: 2, count: 3), 1)
        XCTAssertEqual(SessionDragCoordinator.reorderedIndex(from: 0, before: 2, count: 3), 1)
    }

    @MainActor
    func testLivePaneDetachAndSessionReopenKeepLayoutAndFileAssociation() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TILIX_RUN_APPKIT_SMOKE"] == "1")
        let app = NSApplication.shared
        let savedPaths = PathConfiguration.current
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        PathConfiguration.current = PathConfiguration(applicationSupport: folder)
        let suite = "Milix.Tests.Detach." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer {
            defaults.removePersistentDomain(forName: suite)
            PathConfiguration.current = savedPaths
            try? FileManager.default.removeItem(at: folder)
        }
        let host = MilixApp(profiles: ProfileStore(), settings: AppSettings(defaults: defaults),
                            preferredScreen: try AppKitSmokeDisplay.selected())
        host.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        defer { host.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification)) }
        let first = try XCTUnwrap(host.appWindow)
        let sourceWindow = try XCTUnwrap(first.window)
        let preview = try XCTUnwrap(SessionDragPreview(content: try XCTUnwrap(sourceWindow.contentView), title: "Moving session"))
        let origin = NSPoint(x: sourceWindow.frame.midX, y: sourceWindow.frame.maxY - 40)
        let previousKey = app.keyWindow
        preview.follow(origin)
        XCTAssertTrue(preview.isVisible)
        XCTAssertEqual(preview.frame.width, sourceWindow.frame.width, accuracy: 1)
        XCTAssertGreaterThan(preview.frame.height, 400)
        XCTAssertTrue(app.keyWindow === previousKey)
        let initialX = preview.frame.minX
        preview.follow(NSPoint(x: origin.x + 70, y: origin.y))
        XCTAssertEqual(preview.frame.minX, initialX + 70, accuracy: 1)
        preview.hide()
        XCTAssertFalse(preview.isVisible)
        let original = try XCTUnwrap(first.activeSession)
        let firstID = try XCTUnwrap(original.activeTerminalUUID())
        original.addTerminal(relativeTo: firstID, orientation: .horizontal, side: .after)
        original.resize(uuid: firstID, direction: .right, delta: 86)
        let layout = try XCTUnwrap(original.serialize())
        let file = folder.appendingPathComponent("Session.json")
        try first.saveSession(original, to: file)
        let detachedPane = try XCTUnwrap(original.activeTerminal)
        let panePreview = try XCTUnwrap(SessionDragPreview(content: detachedPane.view, title: detachedPane.terminalTitle))
        panePreview.follow(origin)
        XCTAssertTrue(panePreview.isVisible)
        XCTAssertEqual(panePreview.frame.width, detachedPane.view.bounds.width, accuracy: 1)
        XCTAssertLessThan(panePreview.frame.width, sourceWindow.frame.width)
        panePreview.hide()
        let input = try XCTUnwrap(detachedPane.terminalView as? NSTextInputClient)
        let notFound = NSRange(location: NSNotFound, length: 0)
        func grid(_ label: String) throws -> String {
            let receipt = folder.appendingPathComponent(label)
            input.insertText("stty size > " + Bookmark.quote(receipt.path) + "\r", replacementRange: notFound)
            let deadline = Date().addingTimeInterval(3)
            while (try? Data(contentsOf: receipt).isEmpty) != false, Date() < deadline {
                RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02))
            }
            return try String(contentsOf: receipt, encoding: .utf8)
        }
        let chrome = try XCTUnwrap(detachedPane.view as? TerminalChromeView)
        let fixedGrid = try grid("before-detach")
        XCTAssertFalse(fixedGrid.isEmpty)
        chrome.fixSizeButton.performClick(nil)
        input.insertText("export TILIX_DETACH_MARKER=live\r", replacementRange: notFound)
        detachedPane.perform(.detach)
        let second = try XCTUnwrap(host.appWindow)
        XCTAssertFalse(second === first)
        try AppKitSmokeDisplay.assertPlacement(try XCTUnwrap(second.window))
        let detachedSession = try XCTUnwrap(second.activeSession)
        XCTAssertTrue(detachedSession.activeTerminal === detachedPane)
        XCTAssertEqual(chrome.fixSizeButton.state, .on)
        XCTAssertEqual(try grid("after-pane-detach"), fixedGrid)
        XCTAssertEqual(original.terminalUUIDs(), [firstID])
        let marker = folder.appendingPathComponent("marker")
        input.insertText("print -r -- $TILIX_DETACH_MARKER > '" + marker.path + "'\r", replacementRange: notFound)
        let deadline = Date().addingTimeInterval(4)
        while (try? String(contentsOf: marker, encoding: .utf8)) != "live\n", Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.03))
        }
        XCTAssertEqual(try String(contentsOf: marker, encoding: .utf8), "live\n")

        let detachedURL = folder.appendingPathComponent("Detached.json")
        try second.saveSession(detachedSession, to: detachedURL)
        detachedPane.perform(.detach)
        let third = try XCTUnwrap(host.appWindow)
        XCTAssertFalse(third === second)
        XCTAssertTrue(third.activeSession === detachedSession)
        XCTAssertEqual(third.activeSession?.fileURL, detachedURL.standardizedFileURL)
        XCTAssertEqual(chrome.fixSizeButton.state, .on)
        XCTAssertEqual(try grid("after-session-detach"), fixedGrid)
        XCTAssertTrue(detachedPane.isRunning)

        first.closeSession(uuid: original.uuid)
        try third.openSession(from: file)
        let reopened = try XCTUnwrap(third.activeSession)
        XCTAssertEqual(reopened.root, layout.root)
        XCTAssertEqual(reopened.terminalUUIDs(), layout.root.terminalUUIDs)
        XCTAssertEqual(reopened.fileURL, file.standardizedFileURL)
        try third.openSession(from: file)
        XCTAssertEqual(third.sessions.count, 2)
        XCTAssertTrue(third.activeSession === reopened)
        XCTAssertTrue(third.performAction("win-toggle-tabs"))
        let native = try XCTUnwrap(third.window)
        native.contentView?.layoutSubtreeIfNeeded()
        func findTab(in view: NSView) -> NSButton? {
            if let button = view as? NSButton, button.tag == 1 { return button }
            return view.subviews.lazy.compactMap(findTab(in:)).first
        }
        let tab = try XCTUnwrap(findTab(in: third.tabs))
        let start = tab.convert(NSPoint(x: tab.bounds.midX, y: tab.bounds.midY), to: nil)
        let outside = NSPoint(x: start.x, y: start.y - 180)
        func mouse(_ type: NSEvent.EventType, at location: NSPoint) throws -> NSEvent {
            try XCTUnwrap(NSEvent.mouseEvent(with: type, location: location, modifierFlags: [], timestamp: 0,
                                            windowNumber: native.windowNumber, context: nil,
                                            eventNumber: 0, clickCount: 1, pressure: 1))
        }
        let down = try mouse(.leftMouseDown, at: start)
        let dragged = try mouse(.leftMouseDragged, at: outside)
        let farther = NSPoint(x: outside.x + 75, y: outside.y - 20)
        let moved = try mouse(.leftMouseDragged, at: farther)
        let up = try mouse(.leftMouseUp, at: farther)
        let expectedTitle = tab.title
        native.sendEvent(down)
        native.sendEvent(dragged)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
        let dragWindow = try XCTUnwrap(app.windows.first { $0 is NSPanel && $0.isVisible && $0.title == expectedTitle })
        XCTAssertEqual(dragWindow.frame.width, native.frame.width, accuracy: 1)
        let liveTerminal = try XCTUnwrap(reopened.activeTerminal)
        XCTAssertTrue(dragWindow.contentView === reopened.view)
        XCTAssertTrue(liveTerminal.terminalView.window === dragWindow)
        XCTAssertTrue(liveTerminal.isRunning)
        let liveInput = try XCTUnwrap(liveTerminal.terminalView as? NSTextInputClient)
        let liveMarker = folder.appendingPathComponent("output-during-tab-drag")
        liveInput.insertText("printf live > '\(liveMarker.path)'\r", replacementRange: notFound)
        let liveDeadline = Date().addingTimeInterval(4)
        while !FileManager.default.fileExists(atPath: liveMarker.path), Date() < liveDeadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.03))
        }
        XCTAssertEqual(try String(contentsOf: liveMarker, encoding: .utf8), "live")
        XCTAssertTrue(liveTerminal.terminalView.window === dragWindow)
        XCTAssertTrue((CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]])?
            .contains { $0[kCGWindowNumber as String] as? Int == dragWindow.windowNumber } == true)
        let initialFrame = dragWindow.frame
        native.sendEvent(moved)
        XCTAssertEqual(dragWindow.frame.minX - initialFrame.minX, 75, accuracy: 1)
        XCTAssertEqual(dragWindow.frame.minY - initialFrame.minY, -20, accuracy: 1)
        native.sendEvent(up)
        XCTAssertFalse(dragWindow.isVisible)
        let fourth = try XCTUnwrap(host.appWindow)
        XCTAssertFalse(fourth === third)
        XCTAssertTrue(fourth.activeSession === reopened)
        XCTAssertEqual(fourth.activeSession?.fileURL, file.standardizedFileURL)
        XCTAssertTrue(reopened.activeTerminal?.isRunning == true)
        try AppKitSmokeDisplay.assertPlacement(try XCTUnwrap(fourth.window))
        fourth.window?.close()
        third.window?.close()
        XCTAssertFalse(detachedPane.isRunning)
        XCTAssertFalse(app.windows.contains { $0.isVisible && $0 === third.window })
    }

    @MainActor
    func testTabDropUsesFrontmostWindowAndEscapeRestoresLiveSession() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TILIX_RUN_APPKIT_SMOKE"] == "1")
        let app = NSApplication.shared
        let previous = PathConfiguration.current
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        PathConfiguration.current = PathConfiguration(applicationSupport: directory)
        let suite = "Milix.Tests.TabOverlap." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer {
            defaults.removePersistentDomain(forName: suite)
            PathConfiguration.current = previous
            try? FileManager.default.removeItem(at: directory)
        }
        let settings = AppSettings(defaults: defaults)
        settings.useTabs = true
        let host = MilixApp(profiles: ProfileStore(), settings: settings, preferredScreen: try AppKitSmokeDisplay.selected())
        host.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        let source = try XCTUnwrap(host.appWindow)
        let command = #"""
        printf '\033]2;Drag ready\a'
        IFS= read -r _
        printf '\033[48;2;255;0;255mlive-drag-output\033[0m\r\n\033]2;Drag output received\a'
        IFS= read -r _
        """#
        source.createSession(profileID: try XCTUnwrap(source.activeSession?.activeTerminal?.profileID),
                             workingDirectory: directory.path, command: "/bin/sh -c " + Bookmark.quote(command))
        let older = host.createWindow()
        let newer = host.createWindow()
        defer {
            host.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification))
            for controller in [source, older, newer] { controller.window?.close() }
        }
        let sourceWindow = try XCTUnwrap(source.window)
        let olderWindow = try XCTUnwrap(older.window)
        let newerWindow = try XCTUnwrap(newer.window)
        let sourceScreen = try XCTUnwrap(sourceWindow.screen)
        let destinationScreen: NSScreen
        if let name = ProcessInfo.processInfo.environment["TILIX_TAB_DROP_DISPLAY"] {
            destinationScreen = try XCTUnwrap(NSScreen.screens.first { $0.localizedName == name })
            XCTAssertNotEqual(sourceScreen.frame, destinationScreen.frame)
        } else {
            destinationScreen = sourceScreen
        }
        let screen = destinationScreen.visibleFrame
        let sharedFrame = NSRect(x: screen.minX + 30, y: screen.minY + 40, width: 380, height: 340)
        let sourceSafeArea = sourceScreen.visibleFrame
        let sourceFrame = NSRect(x: sourceSafeArea.minX + 440, y: sourceSafeArea.minY + 40, width: 380, height: 340)
        sourceWindow.setFrame(sourceFrame, display: true)
        newerWindow.setFrame(sharedFrame, display: true)
        olderWindow.setFrame(sharedFrame, display: true)
        for window in [sourceWindow, newerWindow, olderWindow] { window.contentView?.layoutSubtreeIfNeeded() }

        func screenPoint(in bar: SessionTabBarView, window: NSWindow) -> NSPoint {
            window.convertPoint(toScreen: bar.convert(NSPoint(x: bar.bounds.midX, y: bar.bounds.midY), to: nil))
        }
        let hit = screenPoint(in: older.tabs, window: olderWindow)
        func bringToFront(_ window: NSWindow) {
            window.makeKeyAndOrderFront(nil)
            let deadline = Date().addingTimeInterval(2)
            while NSWindow.windowNumber(at: hit, belowWindowWithWindowNumber: 0) != window.windowNumber,
                  Date() < deadline {
                RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02))
            }
            XCTAssertEqual(NSWindow.windowNumber(at: hit, belowWindowWithWindowNumber: 0), window.windowNumber)
        }
        bringToFront(newerWindow)
        XCTAssertTrue(source.tabs.stripAtPoint?(hit) === newer.tabs)
        bringToFront(olderWindow)
        XCTAssertTrue(source.tabs.stripAtPoint?(hit) === older.tabs)
        olderWindow.setFrameOrigin(sharedFrame.offsetBy(dx: 0, dy: 65).origin)
        XCTAssertFalse(older.tabs.containsScreenPoint(hit))
        XCTAssertEqual(NSWindow.windowNumber(at: hit, belowWindowWithWindowNumber: 0), olderWindow.windowNumber)
        XCTAssertNil(source.tabs.stripAtPoint?(hit), "A covered tab strip must not accept a drop through the front window.")
        olderWindow.setFrameOrigin(sharedFrame.origin)

        func tab(in view: NSView) -> NSButton? {
            if let button = view as? NSButton, button.state == .on { return button }
            return view.subviews.lazy.compactMap(tab(in:)).first
        }
        let button = try XCTUnwrap(tab(in: source.tabs))
        let session = try XCTUnwrap(source.activeSession)
        let terminal = try XCTUnwrap(session.activeTerminal)
        func waitForTitle(_ title: String) {
            let deadline = Date().addingTimeInterval(3)
            while terminal.titleVariables["title"] != title, Date() < deadline {
                RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02))
            }
            XCTAssertEqual(terminal.titleVariables["title"], title)
        }
        waitForTitle("Drag ready")
        func centerOfDraggedTab() -> NSPoint {
            button.convert(NSPoint(x: button.bounds.midX, y: button.bounds.midY), to: nil)
        }
        func mouse(_ type: NSEvent.EventType, at point: NSPoint, in window: NSWindow = sourceWindow) throws {
            let event = try XCTUnwrap(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                                                        timestamp: 0, windowNumber: window.windowNumber,
                                                        context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
            window.sendEvent(event)
        }
        let originalOrder = source.sessions.map(\.uuid)
        XCTAssertEqual(originalOrder.count, 2)
        XCTAssertEqual(originalOrder.last, session.uuid)
        let firstSlot = source.tabs.convert(NSPoint(x: source.tabs.bounds.minX + 6, y: source.tabs.bounds.midY), to: nil)
        XCTAssertEqual(source.tabs.insertion(at: firstSlot)?.before, originalOrder.first)
        try mouse(.leftMouseDown, at: centerOfDraggedTab())
        try mouse(.leftMouseDragged, at: firstSlot)
        try mouse(.leftMouseUp, at: firstSlot)
        XCTAssertEqual(source.sessions.map(\.uuid), Array(originalOrder.reversed()))
        XCTAssertTrue(source.activeSession === session)
        XCTAssertTrue(terminal.terminalView.window === sourceWindow)
        sourceWindow.contentView?.layoutSubtreeIfNeeded()

        let start = centerOfDraggedTab()
        let outside = NSPoint(x: start.x, y: start.y - 100)
        try mouse(.leftMouseDown, at: start)
        try mouse(.leftMouseDragged, at: outside)
        let floating = try XCTUnwrap(terminal.terminalView.window)
        XCTAssertTrue(floating is NSPanel)
        let liveView = try XCTUnwrap(terminal.terminalView as? TerminalView)
        func previewContainsMagenta() throws -> Bool {
            let bounds = liveView.bounds
            let bitmap = try XCTUnwrap(NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: Int(ceil(bounds.width)), pixelsHigh: Int(ceil(bounds.height)),
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
            let graphics = try XCTUnwrap(NSGraphicsContext(bitmapImageRep: bitmap))
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = graphics
            liveView.draw(bounds)
            NSGraphicsContext.restoreGraphicsState()
            for y in stride(from: 0, to: bitmap.pixelsHigh, by: 4) {
                for x in stride(from: 0, to: bitmap.pixelsWide, by: 4) {
                    if let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB),
                       color.alphaComponent > 0.9, color.redComponent > 0.9,
                       color.greenComponent < 0.1, color.blueComponent > 0.9 { return true }
                }
            }
            return false
        }
        XCTAssertFalse(try previewContainsMagenta())
        let input = try XCTUnwrap(terminal.terminalView as? NSTextInputClient)
        input.insertText("render\r", replacementRange: NSRange(location: NSNotFound, length: 0))
        waitForTitle("Drag output received")
        let screenText = String(decoding: liveView.getTerminal().getBufferAsData(), as: UTF8.self)
        XCTAssertTrue(screenText.contains("live-drag-output"))
        XCTAssertTrue(try previewContainsMagenta())
        XCTAssertTrue(terminal.terminalView.window === floating)
        let escape = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                                                   timestamp: 0, windowNumber: sourceWindow.windowNumber, context: nil,
                                                   characters: "\u{1B}", charactersIgnoringModifiers: "\u{1B}",
                                                   isARepeat: false, keyCode: 53))
        app.sendEvent(escape)
        try mouse(.leftMouseUp, at: outside)
        XCTAssertFalse(floating.isVisible)
        XCTAssertTrue(terminal.terminalView.window === sourceWindow)
        XCTAssertTrue(source.activeSession === session)

        try mouse(.leftMouseDown, at: start)
        try mouse(.leftMouseDragged, at: outside)
        XCTAssertTrue(terminal.terminalView.window is NSPanel)
        if destinationScreen.frame != sourceScreen.frame {
            let emptySpace = NSPoint(x: sharedFrame.maxX + 80, y: sharedFrame.midY)
            try mouse(.leftMouseDragged, at: sourceWindow.convertPoint(fromScreen: emptySpace))
            let transferredPreview = try XCTUnwrap(terminal.terminalView.window as? NSPanel)
            XCTAssertTrue(transferredPreview.isVisible)
            XCTAssertEqual(transferredPreview.screen?.frame, destinationScreen.frame)
        }
        let destination = sourceWindow.convertPoint(fromScreen: hit)
        try mouse(.leftMouseDragged, at: destination)
        try mouse(.leftMouseUp, at: destination)
        XCTAssertTrue(older.activeSession === session)
        XCTAssertFalse(newer.sessions.contains { $0 === session })
        XCTAssertFalse(source.sessions.contains { $0 === session })
        XCTAssertTrue(terminal.terminalView.window === olderWindow)
        XCTAssertEqual(olderWindow.screen?.frame, destinationScreen.frame)
        XCTAssertTrue(terminal.isRunning)

        var detachedWindowToClose: NSWindow?
        defer { detachedWindowToClose?.close() }
        olderWindow.zoom(nil)
        XCTAssertTrue(olderWindow.isZoomed)
        olderWindow.contentView?.layoutSubtreeIfNeeded()
        let zoomedTab = try XCTUnwrap(tab(in: older.tabs))
        let zoomedStart = zoomedTab.convert(NSPoint(x: zoomedTab.bounds.midX, y: zoomedTab.bounds.midY), to: nil)
        let zoomedOutside = NSPoint(x: zoomedStart.x, y: zoomedStart.y - 100)
        try mouse(.leftMouseDown, at: zoomedStart, in: olderWindow)
        try mouse(.leftMouseDragged, at: zoomedOutside, in: olderWindow)
        let zoomedPreview = try XCTUnwrap(terminal.terminalView.window as? NSPanel)
        XCTAssertTrue(zoomedPreview.isVisible)
        try mouse(.leftMouseUp, at: zoomedOutside, in: olderWindow)
        let detachedWindow = try XCTUnwrap(terminal.terminalView.window)
        if detachedWindow !== olderWindow { detachedWindowToClose = detachedWindow }
        XCTAssertFalse(zoomedPreview.isVisible)
        XCTAssertFalse(detachedWindow is NSPanel)
        XCTAssertFalse(detachedWindow === olderWindow)
        XCTAssertTrue(detachedWindow.isVisible)
        XCTAssertFalse(older.sessions.contains { $0 === session })
        XCTAssertTrue(terminal.isRunning)
    }
}

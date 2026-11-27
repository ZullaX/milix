import AppKit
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
        let missingPane = try XCTUnwrap(imported.root.terminalUUIDs.last)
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
        XCTAssertEqual(session.terminalUUIDs().count, 2)
        XCTAssertTrue(session.activeTerminal?.isRunning == true)
        let restored = try XCTUnwrap(session.terminal(uuid: missingPane))
        XCTAssertTrue(restored.isRunning)
        XCTAssertEqual(restored.localWorkingDirectory, FileManager.default.homeDirectoryForCurrentUser.path)

        host.application(app, open: [fixture, file])
        XCTAssertEqual(controller.sessions.count, 2)
        XCTAssertTrue(controller.activeSession === session)
        XCTAssertEqual(SessionFileService(settings: settings).recentFiles.first, file.standardizedFileURL)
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
        settings.newInstanceMode = .focusWindow
        let host = MilixApp(profiles: ProfileStore(), settings: settings, preferredScreen: try AppKitSmokeDisplay.selected())
        let provider = FinderDirectoryService(openDirectories: host.openFinderDirectories)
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
        input.insertText("export TILIX_DETACH_MARKER=live\r", replacementRange: notFound)
        detachedPane.perform(.detach)
        let second = try XCTUnwrap(host.appWindow)
        XCTAssertFalse(second === first)
        try AppKitSmokeDisplay.assertPlacement(try XCTUnwrap(second.window))
        let detachedSession = try XCTUnwrap(second.activeSession)
        XCTAssertTrue(detachedSession.activeTerminal === detachedPane)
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
}

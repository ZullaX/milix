import AppKit
import XCTest
@testable import Milix
@testable import MilixCore

final class AppWindowIntegrationTests: XCTestCase {
    @MainActor
    func testSessionSelectionToolbarPromptsAndWindowState() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TILIX_RUN_APPKIT_SMOKE"] == "1")
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        app.activate(ignoringOtherApps: true)
        let paths = PathConfiguration.current
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        PathConfiguration.current = PathConfiguration(applicationSupport: folder)
        let suite = "Milix.WindowTest." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer {
            defaults.removePersistentDomain(forName: suite)
            PathConfiguration.current = paths
            try? FileManager.default.removeItem(at: folder)
        }
        let settings = AppSettings(defaults: defaults)
        settings.registerDefaults()
        settings.useTabs = true
        settings.promptOnClose = true
        settings.promptOnCloseProcess = true
        settings.windowSaveState = true
        let profiles = ProfileStore()
        var decisions: [(Bool) -> Void] = []
        let controller = AppWindowController(profiles: profiles, settings: settings, preferredScreen: try AppKitSmokeDisplay.selected()) { _, _, _, decision in
            decisions.append(decision)
        }
        controller.launch()
        let window = try XCTUnwrap(controller.window)
        try AppKitSmokeDisplay.assertPlacement(window)
        let first = try XCTUnwrap(controller.activeSession)
        let firstTerminal = try XCTUnwrap(first.activeTerminal)
        var vivid = profiles.createProfile(name: "Vivid")
        vivid.useThemeColors = false
        vivid.backgroundColor = "#1a45ed"
        vivid.backgroundTransparencyPercent = 35
        try profiles.update(vivid, id: vivid.id)
        let second = controller.createSession(profileID: vivid.id, workingDirectory: folder.path)
        XCTAssertEqual(controller.sessions.count, 2)
        XCTAssertTrue(controller.tabsVisible)
        XCTAssertFalse(controller.sidebarVisible)
        second.name = "Logs"
        XCTAssertTrue(window.title.contains("Logs"))
        let firstTab = try XCTUnwrap(descendants(try XCTUnwrap(window.contentView), of: SessionTabBarView.self).first)
        try XCTUnwrap(descendants(firstTab, of: NSButton.self).first { $0.tag == 0 }).performClick(nil)
        XCTAssertTrue(controller.activeSession === first)
        XCTAssertTrue(window.firstResponder === firstTerminal.terminalView)
        XCTAssertTrue(second.activeTerminal?.isRunning == true)

        for position in [Position.left, .right, .bottom, .top] {
            settings.tabPosition = position
            window.contentView?.layoutSubtreeIfNeeded()
            XCTAssertTrue(controller.tabsVisible)
        }
        settings.useTabs = false
        XCTAssertFalse(controller.tabsVisible)
        XCTAssertFalse(controller.sidebarVisible)
        settings.sidebarOnRight = true
        let content = try XCTUnwrap(window.contentView)
        content.layoutSubtreeIfNeeded()
        let terminalSize = firstTerminal.terminalView.frame.size
        let launcher = try XCTUnwrap(descendants(content, of: NSButton.self)
            .first { $0.identifier?.rawValue == "win-view-sidebar" })
        XCTAssertEqual(launcher.title, "1 / 2")
        launcher.performClick(nil)
        XCTAssertTrue(controller.sidebarVisible)
        XCTAssertEqual(launcher.state, .on)
        let sidebarTable = try XCTUnwrap(descendants(content, of: NSTableView.self).first)
        XCTAssertTrue(window.firstResponder === sidebarTable)
        let selectedRow = try XCTUnwrap(sidebarTable.rowView(atRow: 0, makeIfNecessary: true))
        XCTAssertTrue(selectedRow.isSelected)
        XCTAssertEqual(selectedRow.interiorBackgroundStyle, .normal)
        content.layoutSubtreeIfNeeded()
        XCTAssertEqual(firstTerminal.terminalView.frame.size, terminalSize)
        XCTAssertEqual(sidebarTable.selectionHighlightStyle, .none)

        func rowBitmap(_ row: NSTableRowView) throws -> NSBitmapImageRep {
            row.displayIfNeeded()
            let bitmap = try XCTUnwrap(row.bitmapImageRepForCachingDisplay(in: row.bounds))
            row.cacheDisplay(in: row.bounds, to: bitmap)
            return bitmap
        }
        let markedRow = try rowBitmap(selectedRow)
        sidebarTable.selectRowIndexes([1], byExtendingSelection: false)
        XCTAssertFalse(selectedRow.isSelected)
        let unmarkedRow = try rowBitmap(selectedRow)
        sidebarTable.selectRowIndexes([0], byExtendingSelection: false)

        let centerX = markedRow.pixelsWide / 2
        let centerY = markedRow.pixelsHigh / 2
        func rowPixel(_ image: NSBitmapImageRep, y: Int) throws -> NSColor {
            try XCTUnwrap(image.colorAt(x: centerX, y: y)?.usingColorSpace(.sRGB))
        }
        XCTAssertEqual(try rowPixel(markedRow, y: centerY), try rowPixel(unmarkedRow, y: centerY))
        let topEdge = try (0..<max(1, markedRow.pixelsHigh / 20)).first {
            try rowPixel(markedRow, y: $0) != rowPixel(unmarkedRow, y: $0)
        }
        let stroke = try rowPixel(markedRow, y: XCTUnwrap(topEdge))
        XCTAssertEqual(stroke.redComponent, stroke.greenComponent, accuracy: 0.06)
        XCTAssertEqual(stroke.greenComponent, stroke.blueComponent, accuracy: 0.06)

        let outside = NSPoint(x: content.bounds.minX + 10, y: content.bounds.midY)
        let point = content.convert(outside, to: nil)
        let outsideClick = try XCTUnwrap(NSEvent.mouseEvent(with: .leftMouseDown, location: point, modifierFlags: [],
                                                            timestamp: 0, windowNumber: window.windowNumber,
                                                            context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
        content.hitTest(content.superview?.convert(point, from: nil) ?? point)?.mouseDown(with: outsideClick)
        XCTAssertFalse(controller.sidebarVisible)
        XCTAssertEqual(launcher.state, .off)
        XCTAssertTrue(window.firstResponder === firstTerminal.terminalView)
        launcher.performClick(nil)
        XCTAssertTrue(controller.sidebarVisible)
        content.layoutSubtreeIfNeeded()
        let deadline = Date().addingTimeInterval(2)
        while Date() < deadline && (first.thumbnail == nil || second.thumbnail == nil) {
            RunLoop.main.run(until: Date().addingTimeInterval(0.03))
        }
        let firstImage = try XCTUnwrap(first.thumbnail)
        let secondImage = try XCTUnwrap(second.thumbnail)
        XCTAssertNotEqual(firstImage.size, .zero)
        XCTAssertFalse(firstImage === secondImage)
        func containsColor(in image: NSImage, matching predicate: (NSColor) -> Bool) throws -> Bool {
            let bitmap = try XCTUnwrap(image.tiffRepresentation.flatMap(NSBitmapImageRep.init(data:)))
            for y in 0..<bitmap.pixelsHigh {
                for x in 0..<bitmap.pixelsWide {
                    if let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB),
                       color.alphaComponent > 0.9, predicate(color) { return true }
                }
            }
            return false
        }
        XCTAssertTrue(try containsColor(in: secondImage) { $0.blueComponent > 0.7 && $0.redComponent < 0.2 })
        for (row, image) in [firstImage, secondImage].enumerated() {
            let cell = try XCTUnwrap(sidebarTable.view(atColumn: 0, row: row, makeIfNecessary: true))
            let preview = try XCTUnwrap(descendants(cell, of: NSImageView.self).first)
            XCTAssertTrue(preview.image === image)
            XCTAssertGreaterThan(preview.frame.height, 40)
        }
        let inactiveInput = try XCTUnwrap(second.activeTerminal?.terminalView as? NSTextInputClient)
        inactiveInput.insertText("printf '\\033[48;2;232;27;24m             \\033[0m\\n\\033[38;2;245;250;45mWWWWWWWWWWWWWWWWWWWWWWWW\\033[0m\\n'\r",
                                 replacementRange: NSRange(location: NSNotFound, length: 0))
        let refreshDeadline = Date().addingTimeInterval(2)
        while Date() < refreshDeadline && second.thumbnail === secondImage {
            RunLoop.main.run(until: Date().addingTimeInterval(0.03))
        }
        let refreshed = try XCTUnwrap(second.thumbnail)
        XCTAssertFalse(refreshed === secondImage)
        XCTAssertNotEqual(refreshed.tiffRepresentation, secondImage.tiffRepresentation)
        XCTAssertTrue(try containsColor(in: refreshed) { $0.redComponent > 0.7 && $0.blueComponent < 0.25 })
        XCTAssertTrue(try containsColor(in: refreshed) {
            $0.redComponent > 0.45 && $0.greenComponent > 0.55 && $0.blueComponent < 0.65
        }, "A foreground-only yellow glyph must survive thumbnail capture.")
        XCTAssertTrue(controller.activeSession === first)
        func sidebarKey(_ code: UInt16, _ characters: String) throws -> NSEvent {
            try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                                          timestamp: 0, windowNumber: window.windowNumber, context: nil,
                                          characters: characters, charactersIgnoringModifiers: characters,
                                          isARepeat: false, keyCode: code))
        }
        sidebarTable.selectRowIndexes([1], byExtendingSelection: false)
        XCTAssertTrue(controller.activeSession === first)
        sidebarTable.keyDown(with: try sidebarKey(36, "\r"))
        XCTAssertTrue(controller.activeSession === second)
        XCTAssertFalse(controller.sidebarVisible)
        XCTAssertEqual(launcher.title, "2 / 2")
        launcher.performClick(nil)
        sidebarTable.keyDown(with: try sidebarKey(53, "\u{1B}"))
        XCTAssertFalse(controller.sidebarVisible)
        XCTAssertTrue(window.firstResponder === second.activeTerminal?.terminalView)
        launcher.performClick(nil)
        sidebarTable.selectRowIndexes([0], byExtendingSelection: false)
        sidebarTable.keyDown(with: try sidebarKey(36, "\r"))
        XCTAssertTrue(controller.activeSession === first)

        let button = try XCTUnwrap(descendants(try XCTUnwrap(window.contentView), of: NSButton.self)
            .first { $0.identifier?.rawValue == "session-add-right" })
        button.performClick(nil)
        XCTAssertEqual(first.terminalUUIDs().count, 2)
        controller.installMainMenu()
        let inputItem = try XCTUnwrap(app.mainMenu?.items.compactMap(\.submenu)
            .flatMap(\.items).first { $0.representedObject as? String == "session-synchronize-input" })
        XCTAssertEqual(inputItem.title, UIStrings.text("Synchronize Input"))
        XCTAssertEqual(inputItem.state, .off)

        let toolbar = try XCTUnwrap(button.superview as? NSStackView)
        XCTAssertEqual(toolbar.arrangedSubviews.suffix(2).map(\.identifier?.rawValue), ["terminal-find", "actions"])
        let actions = controller.toolbarActionsMenu()
        XCTAssertEqual(actions.items.map { $0.representedObject as? String }, [
            "app-new-window", nil, "session-open", "session-save", "session-save-as", nil,
            "session-name", "session-synchronize-input", nil, "app-preferences", "app-shortcuts", "app-about"
        ])
        XCTAssertEqual(actions.items.filter(\.isSeparatorItem).count, 3)
        let toolbarInput = try XCTUnwrap(actions.items.first { $0.representedObject as? String == "session-synchronize-input" })
        XCTAssertEqual(toolbarInput.state, .off)
        XCTAssertTrue(app.sendAction(try XCTUnwrap(toolbarInput.action), to: toolbarInput.target, from: toolbarInput))
        XCTAssertTrue(first.synchronizeInput)
        XCTAssertEqual(inputItem.state, .on)
        XCTAssertEqual(controller.toolbarActionsMenu().items.first { $0.representedObject as? String == "session-synchronize-input" }?.state, .on)
        XCTAssertTrue(controller.performAction("win-switch-to-session-1"))
        XCTAssertTrue(controller.activeSession === second)
        XCTAssertEqual(controller.toolbarActionsMenu().items.first { $0.representedObject as? String == "session-synchronize-input" }?.state, .off)
        controller.reorderSession(from: 1, to: 0)
        XCTAssertEqual(controller.sessions.map(\.uuid), [second.uuid, first.uuid])
        XCTAssertTrue(controller.activeSession === second)

        window.performClose(nil)
        XCTAssertEqual(decisions.count, 1)
        XCTAssertTrue(window.isVisible)
        try XCTUnwrap(decisions.popLast())(false)
        XCTAssertEqual(controller.sessions.count, 2)

        let custom = profiles.createProfile(name: "Busy")
        var busyProfile = custom
        busyProfile.useCustomCommand = true
        busyProfile.customCommand = "/bin/sleep 10"
        try profiles.update(busyProfile, id: custom.id)
        let busy = controller.createSession(profileID: custom.id, workingDirectory: nil)
        XCTAssertTrue(busy.hasBusyProcesses)
        controller.closeSession(uuid: busy.uuid)
        XCTAssertEqual(decisions.count, 1)
        try XCTUnwrap(decisions.popLast())(true)
        XCTAssertEqual(controller.sessions.count, 2)

        let entered = expectation(forNotification: NSWindow.didEnterFullScreenNotification, object: window)
        controller.toggleFullscreen()
        wait(for: [entered], timeout: 8)
        try AppKitSmokeDisplay.assertPlacement(window)
        XCTAssertTrue(window.styleMask.contains(.fullScreen))
        let exited = expectation(forNotification: NSWindow.didExitFullScreenNotification, object: window)
        controller.toggleFullscreen()
        wait(for: [exited], timeout: 8)
        try AppKitSmokeDisplay.assertPlacement(window)
        XCTAssertFalse(window.styleMask.contains(.fullScreen))

        controller.closeSession(uuid: second.uuid)
        XCTAssertEqual(controller.sessions.count, 1)
        window.setContentSize(NSSize(width: 710, height: 505))
        let savedFrame = window.frame
        window.performClose(nil)
        XCTAssertFalse(window.isVisible)
        XCTAssertFalse(firstTerminal.isRunning)
        XCTAssertEqual(settings.savedWindowFrame.map(NSRectFromString), savedFrame)
        let restored = AppWindowController(profiles: profiles, settings: settings, preferredScreen: try AppKitSmokeDisplay.selected())
        XCTAssertEqual(restored.window?.frame, savedFrame)
    }

    @MainActor
    func testMovingLastPaneBetweenWindowsRetainsLiveShell() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TILIX_RUN_APPKIT_SMOKE"] == "1")
        let app = NSApplication.shared
        let paths = PathConfiguration.current
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        PathConfiguration.current = PathConfiguration(applicationSupport: directory)
        defer { PathConfiguration.current = paths; try? FileManager.default.removeItem(at: directory) }
        let profiles = ProfileStore()
        let settings = AppSettings(defaults: try XCTUnwrap(UserDefaults(suiteName: "Milix.TransferTest." + UUID().uuidString)))
        let host = MilixApp(profiles: profiles, settings: settings, preferredScreen: try AppKitSmokeDisplay.selected())
        host.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        defer { host.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification)) }
        let first = try XCTUnwrap(host.appWindow)
        settings.themeVariant = .dark
        XCTAssertEqual(app.appearance?.name, .darkAqua)
        settings.themeVariant = .light
        XCTAssertEqual(app.appearance?.name, .aqua)
        settings.themeVariant = .system
        XCTAssertNil(app.appearance)
        let preferences = app.mainMenu?.items.first?.submenu?.items.first { $0.keyEquivalent == "," }
        XCTAssertEqual(preferences?.title, UIStrings.text("Preferences…"))
        let source = try XCTUnwrap(first.activeSession)
        let moved = try XCTUnwrap(source.activeTerminal)
        let input = try XCTUnwrap(moved.terminalView as? NSTextInputClient)
        let range = NSRange(location: NSNotFound, length: 0)
        input.insertText("export TILIX_TRANSFER_MARKER=kept\r", replacementRange: range)
        let second = host.createWindow()
        try AppKitSmokeDisplay.assertPlacement(try XCTUnwrap(second.window))
        let destination = try XCTUnwrap(second.activeSession)
        let anchor = try XCTUnwrap(destination.activeTerminalUUID())
        XCTAssertTrue(destination.moveTerminal(moved, beside: anchor, quadrant: .left))
        XCTAssertNil(source.root)
        XCTAssertFalse(first.window?.isVisible == true)
        XCTAssertTrue(destination.activeTerminal === moved)
        XCTAssertEqual(destination.terminalUUIDs(), [moved.uuid, anchor])
        XCTAssertTrue(second.window?.firstResponder === moved.terminalView)
        XCTAssertTrue(moved.isRunning)
        let marker = directory.appendingPathComponent("moved")
        input.insertText("print -r -- $TILIX_TRANSFER_MARKER > '" + marker.path + "'\r", replacementRange: range)
        let deadline = Date().addingTimeInterval(4)
        while (try? String(contentsOf: marker, encoding: .utf8)) != "kept\n", Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.03))
        }
        XCTAssertEqual(try String(contentsOf: marker, encoding: .utf8), "kept\n")
        second.window?.close()
        XCTAssertFalse(moved.isRunning)
        XCTAssertFalse(app.windows.contains { $0.isVisible && $0 === second.window })
    }

    private func descendants<T: NSView>(_ view: NSView, of type: T.Type) -> [T] {
        view.subviews.flatMap { child in
            (child as? T).map { [$0] } ?? descendants(child, of: type)
        }
    }
}

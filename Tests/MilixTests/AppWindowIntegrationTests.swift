import AppKit
import XCTest
@testable import Milix
@testable import MilixCore

final class AppWindowIntegrationTests: XCTestCase {
    @MainActor
    func testSidebarDigitsSelectSessionOnReleaseWithZeroAsTenth() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TILIX_RUN_APPKIT_SMOKE"] == "1")
        _ = NSApplication.shared
        let sidebar = SidebarViewController()
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 260, height: 440),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.contentViewController = sidebar
        if let screen = try AppKitSmokeDisplay.selected() { window.keepOnScreen(screen) }
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }
        try AppKitSmokeDisplay.assertPlacement(window)
        let entries = (1...11).map { SessionListItem(uuid: String($0), name: "Session \($0)",
                                                    notifications: [], hasNewOutput: false) }
        sidebar.display(entries, selected: "1")
        sidebar.focus()
        let table = try XCTUnwrap((sidebar.view as? NSScrollView)?.documentView as? NSTableView)
        XCTAssertTrue(window.firstResponder === table)
        var chosen: [String] = []
        sidebar.onSelect = { chosen.append($0) }
        func key(_ type: NSEvent.EventType, _ character: String, code: UInt16, repeating: Bool = false) throws -> NSEvent {
            try XCTUnwrap(NSEvent.keyEvent(with: type, location: .zero, modifierFlags: [],
                                          timestamp: 0, windowNumber: window.windowNumber, context: nil,
                                          characters: character, charactersIgnoringModifiers: character,
                                          isARepeat: repeating, keyCode: code))
        }

        table.keyDown(with: try key(.keyDown, "0", code: 29))
        table.keyDown(with: try key(.keyDown, "0", code: 29, repeating: true))
        XCTAssertTrue(chosen.isEmpty)
        table.keyUp(with: try key(.keyUp, "0", code: 29))
        table.keyUp(with: try key(.keyUp, "2", code: 19))
        XCTAssertEqual(chosen, ["10", "2"])

        sidebar.display(Array(entries.prefix(2)), selected: "1")
        table.keyUp(with: try key(.keyUp, "0", code: 29))
        XCTAssertEqual(chosen, ["10", "2"])
    }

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
        let controller = AppWindowController(profiles: profiles, settings: settings,
                                             preferredScreen: try AppKitSmokeDisplay.selected(),
                                             confirm: { _, _, _, decision in decisions.append(decision) })
        controller.launch()
        let window = try XCTUnwrap(controller.window)
        try AppKitSmokeDisplay.assertPlacement(window)
        let first = try XCTUnwrap(controller.activeSession)
        let firstTerminal = try XCTUnwrap(first.activeTerminal)
        var vivid = profiles.createProfile(name: "Vivid")
        vivid.useThemeColors = false
        vivid.backgroundColor = "#1a45ed"
        // Use large glyphs so the thumbnail still contains yellow pixels after
        // downsampling against the saturated blue background.
        vivid.useSystemFont = false
        vivid.font = "Menlo 28"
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
        XCTAssertTrue(try containsColor(in: secondImage) {
            // AppKit color conversion and the translucent pane can shift channel values.
            $0.blueComponent > 0.7 && $0.blueComponent - max($0.redComponent, $0.greenComponent) > 0.45
        })
        for (row, image) in [firstImage, secondImage].enumerated() {
            let cell = try XCTUnwrap(sidebarTable.view(atColumn: 0, row: row, makeIfNecessary: true))
            let preview = try XCTUnwrap(descendants(cell, of: NSImageView.self).first)
            XCTAssertTrue(preview.image === image)
            XCTAssertGreaterThan(preview.frame.height, 40)
        }
        let inactiveInput = try XCTUnwrap(second.activeTerminal?.terminalView as? NSTextInputClient)
        inactiveInput.insertText("printf '\\033[48;2;232;27;24m             \\033[0m\\n\\033[38;2;245;250;45mWWWWWWWWWWWWWWWWWWWWWWWW\\033[0m\\n'\r",
                                 replacementRange: NSRange(location: NSNotFound, length: 0))
        func hasRedBackground(_ image: NSImage) throws -> Bool {
            try containsColor(in: image) { $0.redComponent > 0.7 && $0.blueComponent < 0.25 }
        }
        func hasYellowGlyph(_ image: NSImage) throws -> Bool {
            try containsColor(in: image) {
                $0.redComponent > 0.45 && $0.greenComponent > 0.55 && $0.blueComponent < 0.65
            }
        }
        let refreshDeadline = Date().addingTimeInterval(2)
        while Date() < refreshDeadline {
            if let image = second.thumbnail, image !== secondImage,
               try hasRedBackground(image), try hasYellowGlyph(image) { break }
            RunLoop.main.run(until: Date().addingTimeInterval(0.03))
        }
        let refreshed = try XCTUnwrap(second.thumbnail)
        XCTAssertFalse(refreshed === secondImage)
        XCTAssertNotEqual(refreshed.tiffRepresentation, secondImage.tiffRepresentation)
        XCTAssertTrue(try hasRedBackground(refreshed))
        XCTAssertTrue(try hasYellowGlyph(refreshed), "A foreground-only yellow glyph must survive thumbnail capture.")
        XCTAssertTrue(controller.activeSession === first)
        func sidebarKey(_ code: UInt16, _ characters: String, modifiers: NSEvent.ModifierFlags = [],
                        type: NSEvent.EventType = .keyDown) throws -> NSEvent {
            try XCTUnwrap(NSEvent.keyEvent(with: type, location: .zero, modifierFlags: modifiers,
                                          timestamp: 0, windowNumber: window.windowNumber, context: nil,
                                          characters: characters, charactersIgnoringModifiers: characters,
                                          isARepeat: false, keyCode: code))
        }
        sidebarTable.selectRowIndexes([1], byExtendingSelection: false)
        let router = ActionRouter(window: controller)
        let shortcuts = ShortcutManager(settings: settings, profiles: profiles) { router }
        let moveUp = try sidebarKey(116, "\u{F72C}", modifiers: .control)
        let moveDown = try sidebarKey(121, "\u{F72D}", modifiers: .control)
        XCTAssertNil(shortcuts.handleKeyEvent(moveUp))
        XCTAssertEqual(sidebarTable.selectedRow, 0)
        XCTAssertTrue(controller.activeSession === first)
        XCTAssertTrue(controller.sidebarVisible)
        XCTAssertEqual(launcher.title, "2 / 2")
        XCTAssertNil(shortcuts.handleKeyEvent(moveUp))
        XCTAssertEqual(sidebarTable.selectedRow, 0)
        XCTAssertNil(shortcuts.handleKeyEvent(moveDown))
        XCTAssertEqual(sidebarTable.selectedRow, 1)
        XCTAssertEqual(launcher.title, "1 / 2")
        sidebarTable.keyDown(with: try sidebarKey(36, "\r"))
        XCTAssertTrue(controller.activeSession === second)
        XCTAssertFalse(controller.sidebarVisible)
        XCTAssertEqual(launcher.title, "2 / 2")
        launcher.performClick(nil)
        let escapeDown = try sidebarKey(53, "\u{1B}")
        sidebarTable.keyDown(with: escapeDown)
        sidebarTable.keyDown(with: escapeDown)
        XCTAssertTrue(controller.sidebarVisible)
        XCTAssertTrue(window.firstResponder === sidebarTable)
        sidebarTable.keyUp(with: try sidebarKey(53, "\u{1B}", type: .keyUp))
        XCTAssertFalse(controller.sidebarVisible)
        XCTAssertTrue(window.firstResponder === second.activeTerminal?.terminalView)
        launcher.performClick(nil)
        sidebarTable.selectRowIndexes([0], byExtendingSelection: false)
        sidebarTable.keyDown(with: try sidebarKey(36, "\r"))
        XCTAssertTrue(controller.activeSession === first)

        let temporary = controller.createSession(profileID: profiles.defaultProfileID, workingDirectory: folder.path)
        let temporaryPane = try XCTUnwrap(temporary.activeTerminal)
        controller.activateSession(uuid: first.uuid)
        launcher.performClick(nil)
        let row = try XCTUnwrap(controller.sessions.firstIndex { $0 === temporary })
        sidebarTable.scrollRowToVisible(row)
        let rowBounds = sidebarTable.rect(ofRow: row)
        let clickPoint = sidebarTable.convert(NSPoint(x: rowBounds.midX, y: rowBounds.midY), to: nil)
        let click = try XCTUnwrap(NSEvent.mouseEvent(
            with: .otherMouseDown, location: clickPoint, modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
        ))
        let middle = try XCTUnwrap(click.cgEvent)
        middle.setIntegerValueField(.mouseEventButtonNumber, value: 2)
        let sidebarMiddleClick = try XCTUnwrap(NSEvent(cgEvent: middle))
        settings.middleClickClose = false
        sidebarTable.otherMouseDown(with: sidebarMiddleClick)
        XCTAssertTrue(temporaryPane.isRunning)
        XCTAssertTrue(controller.activeSession === first)
        settings.middleClickClose = true
        sidebarTable.otherMouseDown(with: sidebarMiddleClick)
        XCTAssertFalse(temporaryPane.isRunning)
        XCTAssertFalse(controller.sessions.contains { $0 === temporary })
        XCTAssertTrue(controller.activeSession === first)
        settings.middleClickClose = false
        if controller.sidebarVisible { launcher.performClick(nil) }

        let singleChrome = try XCTUnwrap(firstTerminal.view as? TerminalChromeView)
        XCTAssertFalse(singleChrome.maximizeButton.isEnabled)
        let button = try XCTUnwrap(descendants(try XCTUnwrap(window.contentView), of: NSButton.self)
            .first { $0.identifier?.rawValue == "session-add-right" })
        button.performClick(nil)
        XCTAssertEqual(first.terminalUUIDs().count, 2)
        let pane = try XCTUnwrap(first.activeTerminal)
        let chrome = try XCTUnwrap(pane.view as? TerminalChromeView)
        first.focus(uuid: firstTerminal.uuid)
        let pointerEnter = try XCTUnwrap(NSEvent.enterExitEvent(
            with: .mouseEntered, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, trackingNumber: 0, userData: nil
        ))
        settings.focusFollowMouse = false
        chrome.mouseEntered(with: pointerEnter)
        XCTAssertTrue(first.activeTerminal === firstTerminal)
        settings.focusFollowMouse = true
        chrome.mouseEntered(with: pointerEnter)
        XCTAssertTrue(first.activeTerminal === pane)
        XCTAssertTrue(window.firstResponder === pane.terminalView)
        settings.focusFollowMouse = false

        XCTAssertTrue(chrome.maximizeButton.isEnabled)
        XCTAssertNotNil(chrome.maximizeButton.image)
        XCTAssertEqual(chrome.maximizeButton.toolTip, UIStrings.text("Maximize Terminal"))
        chrome.maximizeButton.performClick(nil)
        XCTAssertEqual(first.maximizedUUID, pane.uuid)
        XCTAssertEqual(chrome.maximizeButton.toolTip, UIStrings.text("Restore Terminal"))
        XCTAssertNotNil(chrome.maximizeButton.image)
        chrome.maximizeButton.performClick(nil)
        XCTAssertNil(first.maximizedUUID)
        XCTAssertTrue(chrome.pendingOutputIndicator.isHidden)
        XCTAssertNotNil(chrome.pendingOutputIndicator.image)
        XCTAssertTrue(chrome.readOnlyIndicator.isHidden)
        pane.perform(.readOnly)
        XCTAssertFalse(chrome.readOnlyIndicator.isHidden)
        pane.perform(.readOnly)
        XCTAssertTrue(chrome.readOnlyIndicator.isHidden)
        controller.installMainMenu()
        let inputItem = try XCTUnwrap(app.mainMenu?.items.compactMap(\.submenu)
            .flatMap(\.items).first { $0.representedObject as? String == "session-synchronize-input" })
        XCTAssertEqual(inputItem.title, UIStrings.text("Synchronize Input"))
        XCTAssertEqual(inputItem.state, .off)

        let toolbar = try XCTUnwrap(button.superview as? NSStackView)
        XCTAssertEqual(toolbar.arrangedSubviews.suffix(2).map(\.identifier?.rawValue), ["terminal-find", "actions"])
        let find = try XCTUnwrap(toolbar.arrangedSubviews.compactMap { $0 as? NSButton }
            .first { $0.identifier?.rawValue == "terminal-find" })
        XCTAssertEqual(find.state, .off)
        find.performClick(nil)
        XCTAssertFalse(chrome.searchBar.isHidden)
        XCTAssertEqual(find.state, .on)
        pane.perform(.find)
        XCTAssertFalse(chrome.searchBar.isHidden)
        find.performClick(nil)
        XCTAssertTrue(chrome.searchBar.isHidden)
        XCTAssertEqual(find.state, .off)
        XCTAssertTrue(controller.window?.firstResponder === pane.terminalView)
        pane.perform(.find)
        controller.activateSession(uuid: second.uuid)
        XCTAssertEqual(find.state, .off)
        controller.activateSession(uuid: first.uuid)
        XCTAssertEqual(find.state, .on)
        chrome.searchBar.dismiss()
        XCTAssertEqual(find.state, .off)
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
        XCTAssertTrue(controller.performAction("win-switch-to-session-2"))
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
        let busyPane = try XCTUnwrap(busy.activeTerminal)
        let busyHeader = try XCTUnwrap((busyPane.view as? TerminalChromeView)?.dragHeader)
        let mouse = try XCTUnwrap(CGEvent(mouseEventSource: nil, mouseType: .otherMouseDown,
                                           mouseCursorPosition: .zero, mouseButton: .center))
        let middleClick = try XCTUnwrap(NSEvent(cgEvent: mouse))
        settings.middleClickClose = false
        busyHeader.otherMouseDown(with: middleClick)
        XCTAssertTrue(decisions.isEmpty)
        XCTAssertTrue(busyPane.isRunning)
        settings.middleClickClose = true
        busyHeader.otherMouseDown(with: middleClick)
        XCTAssertEqual(decisions.count, 1)
        try XCTUnwrap(decisions.popLast())(false)
        XCTAssertTrue(busyPane.isRunning)
        XCTAssertEqual(busy.terminalUUIDs(), [busyPane.uuid])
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

    @MainActor
    func testSessionNotificationCountsAndBackgroundOutputIndicatorAreIndependent() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TILIX_RUN_APPKIT_SMOKE"] == "1")
        _ = NSApplication.shared
        let paths = PathConfiguration.current
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        PathConfiguration.current = PathConfiguration(applicationSupport: folder)
        defer { PathConfiguration.current = paths; try? FileManager.default.removeItem(at: folder) }
        let suite = "Milix.Tests.SessionNotices." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = AppSettings(defaults: defaults)
        settings.useTabs = true
        let profiles = ProfileStore()
        let controller = AppWindowController(profiles: profiles, settings: settings,
                                             preferredScreen: try AppKitSmokeDisplay.selected(),
                                             postNotification: { _, _, _, _ in })
        controller.launch()
        let window = try XCTUnwrap(controller.window)
        let content = try XCTUnwrap(window.contentView)
        defer { window.close() }

        let first = try XCTUnwrap(controller.activeSession)
        first.name = "Foreground test"
        let second = controller.createSession(profileID: profiles.defaultProfileID, workingDirectory: folder.path,
                                              command: "/bin/sh -c 'read wait; printf SECOND-READY; read wait'",
                                              name: "Background test")
        let third = controller.createSession(profileID: profiles.defaultProfileID, workingDirectory: folder.path,
                                             name: "Third test")
        controller.activateSession(uuid: first.uuid)
        let pane = try XCTUnwrap(second.activeTerminal)
        let input = try XCTUnwrap(pane.terminalView as? NSTextInputClient)
        func tab(_ name: String) throws -> NSButton {
            try XCTUnwrap(descendants(controller.tabs, of: NSButton.self).first { $0.title.hasPrefix(name) })
        }
        let secondTab = try tab("Background test")
        XCTAssertNil(secondTab.image)
        input.insertText("\r", replacementRange: NSRange(location: NSNotFound, length: 0))
        let deadline = Date().addingTimeInterval(3)
        while secondTab.image == nil && Date() < deadline {
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02))
        }
        XCTAssertNotNil(secondTab.image)
        XCTAssertEqual(secondTab.title, "Background test")

        func notify(_ session: SessionController, body: String) throws {
            let terminal = try XCTUnwrap(session.activeTerminal)
            controller.sessionDidReceiveNotification(session, terminal: terminal, title: "Test", body: body, kind: .silence)
        }
        try notify(second, body: "First notification")
        try notify(second, body: "Second notification")
        try notify(third, body: "Third notification")
        XCTAssertEqual(secondTab.title, "Background test (2)")
        let notificationDetails = "First notification\n\nSecond notification"
        XCTAssertTrue(secondTab.toolTip?.hasSuffix("\n" + notificationDetails) == true)
        XCTAssertNotNil(secondTab.image)

        settings.useTabs = false
        let toolbar = try XCTUnwrap(descendants(content, of: NSButton.self)
            .first { $0.identifier?.rawValue == "win-view-sidebar" })
        XCTAssertEqual(toolbar.title, "1 / 3 (3)")
        controller.toggleSidebar()
        content.layoutSubtreeIfNeeded()
        let table = try XCTUnwrap(descendants(content, of: NSTableView.self).first)
        let secondRow = try XCTUnwrap(table.view(atColumn: 0, row: 1, makeIfNecessary: true))
        let badge = try XCTUnwrap(descendants(secondRow, of: NSTextField.self)
            .first { $0.identifier?.rawValue == "session-notification-count" })
        XCTAssertFalse(badge.isHidden)
        XCTAssertEqual(badge.stringValue.trimmingCharacters(in: .whitespaces), "2")
        XCTAssertEqual(badge.toolTip, notificationDetails)

        controller.activateSession(uuid: second.uuid)
        XCTAssertEqual(toolbar.title, "2 / 3 (1)")
        XCTAssertEqual(secondTab.title, "Background test")
        XCTAssertEqual(secondTab.toolTip, "Background test")
        XCTAssertNil(secondTab.image)
        controller.closeSession(uuid: third.uuid)
        XCTAssertEqual(toolbar.title, "2 / 2")
    }

    @MainActor
    func testSidebarSlidesFromConfiguredEdgeWithoutResizingTerminal() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TILIX_RUN_APPKIT_SMOKE"] == "1")
        _ = NSApplication.shared
        let paths = PathConfiguration.current
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        PathConfiguration.current = PathConfiguration(applicationSupport: folder)
        defer { PathConfiguration.current = paths; try? FileManager.default.removeItem(at: folder) }
        let suite = "Milix.Tests.SidebarSlide." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = AppSettings(defaults: defaults)
        settings.useTabs = false
        let controller = AppWindowController(profiles: ProfileStore(), settings: settings,
                                             preferredScreen: try AppKitSmokeDisplay.selected())
        controller.launch()
        let window = try XCTUnwrap(controller.window)
        let content = try XCTUnwrap(window.contentView)
        defer { window.close() }
        let terminal = try XCTUnwrap(controller.activeSession?.activeTerminal)
        let size = terminal.terminalView.frame.size
        let table = try XCTUnwrap(descendants(content, of: NSTableView.self).first)
        let sidebar = try XCTUnwrap(table.enclosingScrollView)
        let reducedMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

        func wait(_ condition: () -> Bool) -> Bool {
            let deadline = Date().addingTimeInterval(2)
            while !condition() && Date() < deadline {
                RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02))
            }
            return condition()
        }

        for right in [false, true] {
            settings.sidebarOnRight = right
            controller.toggleSidebar()
            XCTAssertTrue(controller.sidebarVisible)
            XCTAssertFalse(sidebar.isHidden)
            if reducedMotion {
                XCTAssertNil(sidebar.layer?.animation(forKey: "sidebar-slide"))
            } else {
                let opening = try XCTUnwrap(sidebar.layer?.animation(forKey: "sidebar-slide") as? CABasicAnimation)
                let offset = try XCTUnwrap(opening.fromValue as? NSNumber).doubleValue
                XCTAssertEqual(offset, sidebar.bounds.width * (right ? 1 : -1), accuracy: 1)
                XCTAssertTrue(wait { sidebar.layer?.animation(forKey: "sidebar-slide") == nil })
            }
            XCTAssertEqual(terminal.terminalView.frame.size, size)
            XCTAssertTrue(window.firstResponder === table)

            controller.toggleSidebar()
            XCTAssertFalse(controller.sidebarVisible)
            XCTAssertTrue(window.firstResponder === terminal.terminalView)
            if !reducedMotion {
                let closing = try XCTUnwrap(sidebar.layer?.animation(forKey: "sidebar-slide") as? CABasicAnimation)
                let offset = try XCTUnwrap(closing.toValue as? NSNumber).doubleValue
                XCTAssertEqual(offset, sidebar.bounds.width * (right ? 1 : -1), accuracy: 1)
            }
            // Reversing the animation must not let an old completion hide the reopened panel.
            controller.toggleSidebar()
            XCTAssertTrue(wait { sidebar.layer?.animation(forKey: "sidebar-slide") == nil })
            XCTAssertTrue(controller.sidebarVisible)
            XCTAssertFalse(sidebar.isHidden)
            controller.toggleSidebar()
            XCTAssertTrue(wait { sidebar.isHidden })
            XCTAssertEqual(terminal.terminalView.frame.size, size)
        }
        controller.toggleSidebar()
        settings.useTabs = true
        XCTAssertFalse(controller.sidebarVisible)
        XCTAssertTrue(sidebar.isHidden)
        XCTAssertTrue(window.firstResponder === terminal.terminalView)
    }

    @MainActor
    func testWindowTitleEditInsertsScopedVariableAtCaretAndKeepsGlobalTemplate() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TILIX_RUN_APPKIT_SMOKE"] == "1")
        let app = NSApplication.shared
        let paths = PathConfiguration.current
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        PathConfiguration.current = PathConfiguration(applicationSupport: folder)
        defer { PathConfiguration.current = paths; try? FileManager.default.removeItem(at: folder) }
        let suite = "Milix.Tests.WindowTitleEditor." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = AppSettings(defaults: defaults)
        settings.controlClickTitlebar = true
        settings.appTitle = "Before"
        let controller = AppWindowController(profiles: ProfileStore(), settings: settings,
                                             preferredScreen: try AppKitSmokeDisplay.selected())
        controller.launch()
        let window = try XCTUnwrap(controller.window as? TitleEditableWindow)
        defer {
            if let sheet = window.attachedSheet { window.endSheet(sheet) }
            window.close()
        }
        let session = try XCTUnwrap(controller.activeSession)
        session.name = "Build"
        let content = try XCTUnwrap(window.contentView)
        let point = NSPoint(x: window.frame.width / 2, y: content.convert(content.bounds, to: nil).maxY + 2)
        XCTAssertFalse(window.canEditTitle(at: point, modifiers: []))
        XCTAssertTrue(window.canEditTitle(at: point, modifiers: .control))

        let click = try XCTUnwrap(NSEvent.mouseEvent(with: .rightMouseDown, location: point, modifierFlags: .control,
                                                    timestamp: 0, windowNumber: window.windowNumber,
                                                    context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
        window.sendEvent(click)
        let sheet = try XCTUnwrap(window.attachedSheet)
        let form = try XCTUnwrap(sheet.contentView)
        let input = try XCTUnwrap(descendants(form, of: NSTextField.self).first(where: \.isEditable))
        let editor = try XCTUnwrap(input.currentEditor())
        editor.string = "[]"
        editor.selectedRange = NSRange(location: 1, length: 0)

        let variables = try XCTUnwrap(descendants(form, of: TitleTokenButton.self).first)
        let windowVariables = try XCTUnwrap(variables.tokenMenu.item(withTitle: UIStrings.text("Window"))?.submenu)
        let token = try XCTUnwrap(windowVariables.item(withTitle: UIStrings.text("Session name")))
        XCTAssertTrue(app.sendAction(try XCTUnwrap(token.action), to: token.target, from: token))
        XCTAssertEqual(editor.string, "[${sessionName}]")
        let rename = try XCTUnwrap(sheet.defaultButtonCell?.controlView as? NSButton)
        rename.performClick(nil)

        let deadline = Date().addingTimeInterval(2)
        while window.title != "[Build]" && Date() < deadline {
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02))
        }
        XCTAssertEqual(window.title, "[Build]")
        XCTAssertEqual(settings.appTitle, "Before")
        session.name = "Logs"
        XCTAssertEqual(window.title, "[Logs]")
        settings.controlClickTitlebar = false
        XCTAssertTrue(window.canEditTitle(at: point, modifiers: []))
    }

    @MainActor
    func testIconAndWindowTitlesFromPTYExpandIndependently() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TILIX_RUN_APPKIT_SMOKE"] == "1")
        _ = NSApplication.shared
        let paths = PathConfiguration.current
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        PathConfiguration.current = PathConfiguration(applicationSupport: folder)
        defer { PathConfiguration.current = paths; try? FileManager.default.removeItem(at: folder) }
        let suite = "Milix.Tests.OSCTitles." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = AppSettings(defaults: defaults)
        settings.appTitle = "${sessionName} | ${title} | ${activeTerminalTitle} | ${iconTitle}"
        let profiles = ProfileStore()
        let controller = AppWindowController(profiles: profiles, settings: settings,
                                             preferredScreen: try AppKitSmokeDisplay.selected())
        let command = "/bin/sh -c " + Bookmark.quote(#"""
        printf '\033]0;Both\a'
        read -r _
        printf '\033]2;Window\a'
        read -r _
        printf '\033]1;Changed\a'
        read -r _
        printf '\033]1;\a'
        read -r _
        """#)
        let session = controller.createSession(profileID: profiles.defaultProfileID, workingDirectory: folder.path,
                                               title: "Panel label", command: command, name: "Session ${title}")
        controller.launch(createDefaultSession: false)
        let window = try XCTUnwrap(controller.window)
        defer { window.close() }
        let terminal = try XCTUnwrap(session.activeTerminal)
        let input = try XCTUnwrap(terminal.terminalView as? NSTextInputClient)
        func expect(windowTitle: String, terminalTitle: String) {
            let deadline = Date().addingTimeInterval(2)
            while window.title != windowTitle && Date() < deadline {
                RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02))
            }
            XCTAssertEqual(window.title, windowTitle)
            XCTAssertEqual(terminal.titleVariables["title"], terminalTitle)
            XCTAssertEqual(terminal.terminalTitle, "Panel label")
        }
        let replacement = NSRange(location: NSNotFound, length: 0)
        expect(windowTitle: "Session Both | Both | Panel label | Both", terminalTitle: "Both")
        input.insertText("\r", replacementRange: replacement)
        expect(windowTitle: "Session Window | Window | Panel label | Both", terminalTitle: "Window")
        input.insertText("\r", replacementRange: replacement)
        expect(windowTitle: "Session Window | Window | Panel label | Changed", terminalTitle: "Window")
        input.insertText("\r", replacementRange: replacement)
        expect(windowTitle: "Session Window | Window | Panel label | ", terminalTitle: "Window")
    }

    @MainActor
    func testSidebarDropTransfersLivePTYBetweenWindows() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TILIX_RUN_APPKIT_SMOKE"] == "1")
        _ = NSApplication.shared
        let paths = PathConfiguration.current
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        PathConfiguration.current = PathConfiguration(applicationSupport: folder)
        defer { PathConfiguration.current = paths; try? FileManager.default.removeItem(at: folder) }
        let suite = "Milix.Tests.SidebarDrop." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = AppSettings(defaults: defaults)
        settings.useTabs = false
        let host = MilixApp(profiles: ProfileStore(), settings: settings, preferredScreen: try AppKitSmokeDisplay.selected())
        host.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        let source = try XCTUnwrap(host.appWindow)
        let destination = host.createWindow()
        defer {
            host.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification))
            source.window?.close()
            destination.window?.close()
        }
        let session = try XCTUnwrap(source.activeSession)
        let terminal = try XCTUnwrap(session.activeTerminal)
        XCTAssertTrue(terminal.isRunning)

        func sidebar(in controller: AppWindowController) throws -> NSTableView {
            controller.toggleSidebar()
            let content = try XCTUnwrap(controller.window?.contentView)
            content.layoutSubtreeIfNeeded()
            return try XCTUnwrap(descendants(content, of: NSTableView.self).first)
        }
        let sourceTable = try sidebar(in: source)
        let destinationTable = try sidebar(in: destination)
        let writer = try XCTUnwrap(sourceTable.dataSource?.tableView?(sourceTable, pasteboardWriterForRow: 0))
        let drop = SidebarDropInfo(source: sourceTable, destination: try XCTUnwrap(destination.window))
        drop.draggingPasteboard.clearContents()
        XCTAssertTrue(drop.draggingPasteboard.writeObjects([writer]))
        let handler = try XCTUnwrap(destinationTable.dataSource)
        XCTAssertEqual(handler.tableView?(destinationTable, validateDrop: drop, proposedRow: 0, proposedDropOperation: .above), .move)
        XCTAssertTrue(handler.tableView?(destinationTable, acceptDrop: drop, row: 0, dropOperation: .above) == true)
        XCTAssertFalse(source.sessions.contains { $0 === session })
        XCTAssertTrue(destination.sessions.first === session)
        XCTAssertTrue(destination.activeSession === session)
        XCTAssertTrue(terminal.terminalView.window === destination.window)
        XCTAssertTrue(terminal.isRunning)
    }

    private final class SidebarDropInfo: NSObject, NSDraggingInfo {
        let draggingSource: Any?
        let draggingDestinationWindow: NSWindow?
        let draggingPasteboard = NSPasteboard.withUniqueName()
        let draggingSourceOperationMask: NSDragOperation = .move
        let draggingLocation = NSPoint.zero
        let draggedImageLocation = NSPoint.zero
        let draggedImage: NSImage? = nil
        let draggingSequenceNumber = 0
        var draggingFormation: NSDraggingFormation = .none
        var animatesToDestination = false
        var numberOfValidItemsForDrop = 1
        let springLoadingHighlight: NSSpringLoadingHighlight = .none

        init(source: NSTableView, destination: NSWindow) {
            draggingSource = source
            draggingDestinationWindow = destination
        }

        func slideDraggedImage(to screenPoint: NSPoint) {}
        func resetSpringLoading() {}
        func enumerateDraggingItems(options: NSDraggingItemEnumerationOptions, for view: NSView?,
                                    classes: [AnyClass], searchOptions: [NSPasteboard.ReadingOptionKey: Any],
                                    using block: (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void) {}
    }

    private func descendants<T: NSView>(_ view: NSView, of type: T.Type) -> [T] {
        view.subviews.flatMap { child in
            (child as? T).map { [$0] } ?? descendants(child, of: type)
        }
    }
}

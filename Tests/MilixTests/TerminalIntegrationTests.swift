import AppKit
import class SwiftTerm.TerminalView
import XCTest
@testable import Milix
@testable import MilixCore

final class TerminalIntegrationTests: XCTestCase {
    @MainActor
    func testScrollbarRepresentsEachPanesHistory() throws {
        _ = NSApplication.shared
        let engine = SwiftTermEngine()
        let other = SwiftTermEngine()
        for pane in [engine, other] {
            pane.configureDisplay(showScrollbar: true, boldIsBright: true, scrollOnInput: false, scrollOnOutput: false)
            pane.setOverlayScrollbar(true)
        }
        let columns = engine.columns
        let scroller = try XCTUnwrap(engine.view.subviews.compactMap { $0 as? NSScroller }.first)
        let otherScroller = try XCTUnwrap(other.view.subviews.compactMap { $0 as? NSScroller }.first)
        XCTAssertEqual(scroller.alphaValue, 0)
        XCTAssertEqual(otherScroller.alphaValue, 0)
        defer { engine.terminate() }
        try engine.spawn(command: ["/bin/sh", "-c",
                                   #"i=0; while [ "$i" -lt 100 ]; do echo line; i=$((i + 1)); done; read value; while [ "$i" -lt 300 ]; do echo line; i=$((i + 1)); done"#],
                         workingDirectory: nil, environment: [:])
        XCTAssertTrue(waitFor { scroller.isEnabled && scroller.alphaValue == 1 })
        XCTAssertEqual(engine.columns, columns)
        XCTAssertEqual(scroller.scrollerStyle, .legacy)
        XCTAssertGreaterThan(scroller.knobProportion, 0)
        let initialSize = scroller.knobProportion
        XCTAssertLessThan(initialSize, 1)
        engine.feedWireBytes(Data("\n".utf8))
        XCTAssertTrue(waitFor { !engine.isRunning && scroller.knobProportion < initialSize })
        XCTAssertEqual(scroller.doubleValue, 1, accuracy: 0.001)
        engine.scroll(lines: -50)
        XCTAssertGreaterThan(scroller.doubleValue, 0)
        XCTAssertLessThan(scroller.doubleValue, 1)
        engine.scroll(lines: -1_000)
        XCTAssertEqual(scroller.doubleValue, 0, accuracy: 0.001)
        let terminalView = try XCTUnwrap(engine.view as? TerminalView)
        terminalView.feed(text: "\u{1B}[?1049h")
        XCTAssertEqual(scroller.alphaValue, 0)
        terminalView.feed(text: "\u{1B}[?1049l")
        XCTAssertEqual(scroller.alphaValue, 1)
        XCTAssertEqual(otherScroller.alphaValue, 0)
        engine.configureDisplay(showScrollbar: false, boldIsBright: true, scrollOnInput: false, scrollOnOutput: false)
        XCTAssertTrue(scroller.isHidden)
    }

    @MainActor
    func testLivePTYDecodesANSI256AndTrueColor() throws {
        _ = NSApplication.shared
        let engine = SwiftTermEngine()
        defer { engine.terminate() }
        let terminal = try XCTUnwrap(engine.view as? TerminalView).getTerminal()
        try engine.spawn(command: ["/bin/sh", "-c",
                                   #"printf '\033[31mA\033[38;5;202mB\033[38;2;12;34;56;48;2;65;43;21mC\033[0mD'"#],
                         workingDirectory: nil, environment: [:])
        XCTAssertTrue(waitFor { terminal.getCharData(col: 2, row: 0)?.attribute.fg == .trueColor(red: 12, green: 34, blue: 56) })
        XCTAssertEqual(terminal.getCharData(col: 0, row: 0)?.attribute.fg, .ansi256(code: 1))
        XCTAssertEqual(terminal.getCharData(col: 1, row: 0)?.attribute.fg, .ansi256(code: 202))
        XCTAssertEqual(terminal.getCharData(col: 2, row: 0)?.attribute.bg, .trueColor(red: 65, green: 43, blue: 21))
        XCTAssertEqual(terminal.getCharData(col: 3, row: 0)?.attribute.fg, .defaultColor)
    }

    @MainActor
    func testHtopProducesColoredCellsInNewPTY() throws {
        guard let path = ProcessInfo.processInfo.environment["TILIX_TEST_HTOP"] else {
            throw XCTSkip("Set TILIX_TEST_HTOP to the htop executable to exercise it in a real PTY.")
        }
        _ = NSApplication.shared
        let engine = SwiftTermEngine()
        defer { engine.terminate() }
        let terminal = try XCTUnwrap(engine.view as? TerminalView).getTerminal()
        let config = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try "color_scheme=0\n".write(to: config, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: config) }
        try engine.spawn(command: [path], workingDirectory: nil,
                         environment: ["HTOPRC": config.path])
        XCTAssertTrue(waitFor {
            (0..<terminal.rows).contains { row in
                (0..<terminal.cols).contains { column in
                    guard case .ansi256(let color)? = terminal.getCharData(col: column, row: row)?.attribute.fg
                    else { return false }
                    return (1...6).contains(color) || (9...14).contains(color)
                }
            }
        }, "htop should display chromatic ANSI cells.")
        engine.feedWireBytes(Data("q".utf8))
        XCTAssertTrue(waitFor { !engine.isRunning })
    }

    @MainActor
    func testAppKitTerminalLifecycle() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TILIX_RUN_APPKIT_SMOKE"] == "1",
                          "Run explicitly in a macOS GUI session to exercise the general pasteboard.")

        let paths = PathConfiguration.current
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        PathConfiguration.current = PathConfiguration(applicationSupport: folder)
        let suite = "Milix.Integration." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer {
            defaults.removePersistentDomain(forName: suite)
            PathConfiguration.current = paths
            try? FileManager.default.removeItem(at: folder)
        }

        let app = NSApplication.shared
        let settings = AppSettings(defaults: defaults)
        settings.enableTransparency = false
        let profiles = ProfileStore()
        let host = MilixApp(profiles: profiles, settings: settings, preferredScreen: try AppKitSmokeDisplay.selected())
        host.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        let appWindow = try XCTUnwrap(host.appWindow)
        let window = try XCTUnwrap(appWindow.window)
        try AppKitSmokeDisplay.assertPlacement(window)
        XCTAssertTrue(window.isVisible)
        XCTAssertTrue(window.hasShadow)
        let session = try XCTUnwrap(appWindow.activeSession)
        let active = try XCTUnwrap(session.activeTerminal)
        XCTAssertTrue(active.isRunning)
        XCTAssertTrue(window.firstResponder === active.terminalView)
        let terminal = try XCTUnwrap(active.terminalView as? NSTextInputClient)
        defer { host.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification)) }

        let cursorView = try XCTUnwrap(active.terminalView as? TerminalView)
        var cursorProfile = profiles.profile(id: profiles.defaultProfileID)
        XCTAssertEqual(cursorView.getTerminal().options.cursorStyle.tagName, "steadyBlock")
        cursorView.feed(text: "\u{1B}[5 q")
        XCTAssertEqual(cursorView.getTerminal().options.cursorStyle.tagName, "steadyBar")
        cursorProfile.cursorBlinkMode = .on
        try profiles.update(cursorProfile, id: cursorProfile.id)
        XCTAssertEqual(cursorView.getTerminal().options.cursorStyle.tagName, "blinkBlock")
        cursorProfile.cursorBlinkMode = .system
        cursorProfile.useThemeColors = false
        cursorProfile.foregroundColor = "#141414"
        cursorProfile.backgroundColor = "#ffffff"
        cursorProfile.cursorColorsSet = false
        try profiles.update(cursorProfile, id: cursorProfile.id)
        XCTAssertEqual(cursorView.caretColor, cursorView.nativeForegroundColor)
        XCTAssertNotEqual(cursorView.caretColor, cursorView.nativeBackgroundColor)
        cursorProfile.cursorColorsSet = true
        cursorProfile.cursorBackgroundColor = "#ff0000"
        cursorProfile.cursorForegroundColor = "#0000ff"
        try profiles.update(cursorProfile, id: cursorProfile.id)
        XCTAssertEqual(cursorView.caretColor.usingColorSpace(.sRGB)?.redComponent, 1)
        XCTAssertEqual(cursorView.caretTextColor?.usingColorSpace(.sRGB)?.blueComponent, 1)

        cursorProfile.highlightColorsSet = true
        cursorProfile.highlightForegroundColor = "#00ff00"
        cursorProfile.highlightBackgroundColor = "#ff00ff"
        try profiles.update(cursorProfile, id: cursorProfile.id)
        XCTAssertEqual(cursorView.selectedTextForegroundColor.usingColorSpace(.sRGB)?.greenComponent, 1)
        XCTAssertEqual(cursorView.selectedTextBackgroundColor.usingColorSpace(.sRGB)?.blueComponent, 1)
        cursorProfile.highlightColorsSet = false
        try profiles.update(cursorProfile, id: cursorProfile.id)
        XCTAssertEqual(cursorView.selectedTextForegroundColor, .selectedTextColor)
        XCTAssertEqual(cursorView.selectedTextBackgroundColor, .selectedTextBackgroundColor)

        let normalCell = cursorView.caretFrame.size
        let normalFont = cursorView.font
        let normalRows = cursorView.getTerminal().rows
        cursorProfile.cellHeightScale = 1.5
        try profiles.update(cursorProfile, id: cursorProfile.id)
        XCTAssertEqual(cursorView.font, normalFont)
        XCTAssertEqual(cursorView.caretFrame.width, normalCell.width)
        XCTAssertGreaterThan(cursorView.caretFrame.height, normalCell.height)
        XCTAssertLessThan(cursorView.getTerminal().rows, normalRows)
        cursorProfile.cellHeightScale = 1
        try profiles.update(cursorProfile, id: cursorProfile.id)
        XCTAssertEqual(cursorView.caretFrame.size, normalCell)

        let typed = folder.appendingPathComponent("typed")
        let pasted = folder.appendingPathComponent("pasted")
        let firstSize = folder.appendingPathComponent("first-size")
        let secondSize = folder.appendingPathComponent("second-size")

        func type(_ command: String) {
            terminal.insertText(command + "\r", replacementRange: NSRange(location: NSNotFound, length: 0))
        }

        type("printf '%s' ввод-界 > '\(typed.path)'")
        XCTAssertTrue(waitFor { (try? String(contentsOf: typed, encoding: .utf8)) == "ввод-界" })

        type("printf '\\033]0;Milix smoke title\\007'")
        let chrome = try XCTUnwrap(active.view as? TerminalChromeView)
        XCTAssertTrue(waitFor {
            chrome.titleField.stringValue.contains("Milix smoke title")
                && window.title.contains(chrome.titleField.stringValue)
        })

        let title = chrome.titleField
        let header = try XCTUnwrap(title.superview as? TerminalDragHeader)
        header.layoutSubtreeIfNeeded()
        let padding = header.convert(NSPoint(x: 2, y: header.bounds.midY), to: header.superview)
        XCTAssertTrue(header.hitTest(padding) === header)
        let location = title.convert(NSPoint(x: 3, y: title.bounds.midY), to: nil)
        let doubleClick = try XCTUnwrap(NSEvent.mouseEvent(with: .leftMouseDown, location: location, modifierFlags: [],
                                                            timestamp: 0, windowNumber: window.windowNumber,
                                                            context: nil, eventNumber: 0, clickCount: 2, pressure: 1))
        header.mouseDown(with: doubleClick)
        let rename = try XCTUnwrap(window.attachedSheet)
        func renameControl<T: NSView>(in view: NSView, matching: @escaping (T) -> Bool) -> T? {
            if let item = view as? T, matching(item) { return item }
            return view.subviews.lazy.compactMap { renameControl(in: $0, matching: matching) }.first
        }
        func finishRename(_ sheet: NSWindow, as name: String) throws {
            let content = try XCTUnwrap(sheet.contentView)
            let field = try XCTUnwrap(renameControl(in: content, matching: { (field: NSTextField) in field.isEditable }))
            if let editor = field.currentEditor() { editor.string = name }
            else { field.stringValue = name }
            let confirm = try XCTUnwrap(renameControl(in: content, matching: { (button: NSButton) in button.title == UIStrings.text("Rename") }))
            confirm.performClick(nil)
            XCTAssertTrue(waitFor { window.attachedSheet == nil })
        }
        try finishRename(rename, as: "Renamed from header")
        XCTAssertTrue(waitFor { chrome.titleField.stringValue == "Renamed from header" })
        active.overrideTitle = nil
        XCTAssertTrue(appWindow.performAction("session-name"))
        try finishRename(try XCTUnwrap(window.attachedSheet), as: "Renamed session")
        XCTAssertTrue(waitFor { session.name == "Renamed session" && window.title.contains("Renamed session") })
        window.makeFirstResponder(active.terminalView)

        let pasteboard = NSPasteboard.general
        let previous: [NSPasteboardItem] = pasteboard.pasteboardItems?.map { item in
            let snapshot = NSPasteboardItem()
            for type in item.types {
                if let data = item.data(forType: type) { snapshot.setData(data, forType: type) }
            }
            return snapshot
        } ?? []
        var ownedChangeCount = pasteboard.changeCount
        defer {
            if pasteboard.changeCount == ownedChangeCount {
                pasteboard.clearContents()
                if !previous.isEmpty { pasteboard.writeObjects(previous) }
            }
        }

        pasteboard.clearContents()
        pasteboard.setString("printf '%s' pasted-through-view > '\(pasted.path)'", forType: .string)
        ownedChangeCount = pasteboard.changeCount
        XCTAssertTrue(app.sendAction(#selector(NSText.paste(_:)), to: window.firstResponder, from: self))
        type("")
        XCTAssertTrue(waitFor { (try? String(contentsOf: pasted, encoding: .utf8)) == "pasted-through-view" })

        let reviewed = folder.appendingPathComponent("advanced-paste")
        pasteboard.clearContents()
        pasteboard.setString("printf '%s' reviewed > '" + reviewed.path + "'", forType: .string)
        ownedChangeCount = pasteboard.changeCount
        active.perform(.advancedPaste)
        let sheet = try XCTUnwrap(window.attachedSheet)
        func pasteButton(in view: NSView) -> NSButton? {
            if let button = view as? NSButton, button.title == UIStrings.text("Paste") { return button }
            return view.subviews.lazy.compactMap(pasteButton(in:)).first
        }
        try XCTUnwrap(sheet.contentView.flatMap(pasteButton(in:))).performClick(nil)
        XCTAssertTrue(waitFor { window.attachedSheet == nil })
        type("")
        XCTAssertTrue(waitFor { (try? String(contentsOf: reviewed, encoding: .utf8)) == "reviewed" })

        type("printf '\\n%s%s\\n' tilix-copy- sentinel")
        XCTAssertTrue(waitFor {
            window.firstResponder?.selectAll(nil)
            guard app.sendAction(#selector(NSText.copy(_:)), to: window.firstResponder, from: self) else { return false }
            ownedChangeCount = pasteboard.changeCount
            return pasteboard.string(forType: .string)?.components(separatedBy: .newlines)
                .contains("tilix-copy-sentinel") == true
        })

        active.perform(.find)
        let findBar = chrome.searchBar
        XCTAssertFalse(findBar.isHidden)
        func searchField(_ view: NSView) -> NSSearchField? {
            if let field = view as? NSSearchField { return field }
            return view.subviews.lazy.compactMap(searchField).first
        }
        let field = try XCTUnwrap(searchField(findBar))
        field.stringValue = "tilix-copy-sentinel"
        findBar.perform(.forward)
        active.perform(.copy)
        ownedChangeCount = pasteboard.changeCount
        XCTAssertEqual(pasteboard.string(forType: .string), "tilix-copy-sentinel")
        func findClose(_ view: NSView) -> NSButton? {
            if let button = view as? NSButton, button.toolTip == UIStrings.text("Close find bar") { return button }
            return view.subviews.lazy.compactMap(findClose).first
        }
        try XCTUnwrap(findClose(findBar)).performClick(nil)
        XCTAssertTrue(findBar.isHidden)

        type("stty size > '\(firstSize.path)'")
        XCTAssertTrue(waitFor { FileManager.default.fileExists(atPath: firstSize.path) })
        window.setContentSize(NSSize(width: 580, height: 410))
        window.layoutIfNeeded()
        type("stty size > '\(secondSize.path)'")
        XCTAssertTrue(waitFor { FileManager.default.fileExists(atPath: secondSize.path) })
        let sizeBefore = try String(contentsOf: firstSize, encoding: .utf8)
        let sizeAfter = try String(contentsOf: secondSize, encoding: .utf8)
        let before = sizeBefore.split(whereSeparator: \.isWhitespace).compactMap { Int($0) }
        let after = sizeAfter.split(whereSeparator: \.isWhitespace).compactMap { Int($0) }
        XCTAssertEqual(before.count, 2)
        XCTAssertEqual(after.count, 2)
        XCTAssertTrue(zip(before, after).allSatisfy { $0 > $1 && $1 > 0 }, "\(before) → \(after)")

        let original = active.snapshot()
        func terminalSize(_ filename: String) throws -> [Int] {
            let path = folder.appendingPathComponent(filename)
            type("stty size > '" + path.path + "'")
            XCTAssertTrue(waitFor { (try? String(contentsOf: path, encoding: .utf8))?.contains("\n") == true })
            return try String(contentsOf: path, encoding: .utf8)
                .split(whereSeparator: \.isWhitespace).compactMap { Int($0) }
        }

        active.perform(.zoomIn)
        let zoomed = try terminalSize("zoomed-size")
        XCTAssertLessThan(try XCTUnwrap(zoomed.last), try XCTUnwrap(after.last))
        active.perform(.zoomOut)
        active.perform(.zoomNormal)
        XCTAssertEqual(try terminalSize("normal-size"), after)

        func scroll(_ delta: Int32, flags: CGEventFlags) throws -> NSEvent {
            let event = try XCTUnwrap(CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1,
                                             wheel1: delta, wheel2: 0, wheel3: 0))
            event.flags = flags
            return try XCTUnwrap(NSEvent(cgEvent: event))
        }
        let zoomUp = try scroll(1, flags: .maskControl)
        settings.controlScrollZoom = false
        XCTAssertFalse(chrome.handleZoomScroll(zoomUp))
        let normalPoints = cursorView.font.pointSize
        settings.controlScrollZoom = true
        XCTAssertFalse(chrome.handleZoomScroll(try scroll(1, flags: [.maskControl, .maskShift])))
        let center = cursorView.convert(NSPoint(x: cursorView.bounds.midX, y: cursorView.bounds.midY), to: nil)
        let headerPoint = header.convert(NSPoint(x: header.bounds.midX, y: header.bounds.midY), to: nil)
        XCTAssertFalse(TerminalChromeView.routeZoomScroll(zoomUp, in: window, at: headerPoint))
        XCTAssertTrue(TerminalChromeView.routeZoomScroll(zoomUp, in: window, at: center))
        XCTAssertGreaterThan(cursorView.font.pointSize, normalPoints)
        XCTAssertLessThan(try XCTUnwrap(terminalSize("scroll-zoom-size").last), try XCTUnwrap(after.last))
        XCTAssertTrue(chrome.handleZoomScroll(try scroll(-1, flags: .maskControl)))
        XCTAssertEqual(cursorView.font.pointSize, normalPoints, accuracy: 0.01)

        let profileID = profiles.defaultProfileID
        var profile = profiles.profile(id: profileID)
        profile.backgroundTransparencyPercent = 30
        profile.useThemeColors = false
        profile.backgroundColor = "#123456"
        profile.useSystemFont = false
        profile.font = "Menlo 20"
        try profiles.update(profile, id: profileID)
        XCTAssertLessThan(try XCTUnwrap(terminalSize("profile-size").last), try XCTUnwrap(after.last))
        XCTAssertTrue(window.isOpaque)
        settings.enableTransparency = true
        XCTAssertFalse(window.isOpaque)
        XCTAssertEqual(active.backgroundOpacity, 0.7, accuracy: 0.001)
        settings.enableTransparency = false
        XCTAssertTrue(window.isOpaque)

        active.perform(.readOnly)
        XCTAssertTrue(active.snapshot().isReadOnly)
        let blocked = folder.appendingPathComponent("read-only")
        type("touch '" + blocked.path + "'")
        active.perform(.readOnly)
        let unblocked = folder.appendingPathComponent("read-write")
        type("touch '" + unblocked.path + "'")
        XCTAssertTrue(waitFor { FileManager.default.fileExists(atPath: unblocked.path) })
        XCTAssertFalse(FileManager.default.fileExists(atPath: blocked.path))
        XCTAssertEqual(active.snapshot().isReadOnly, original.isReadOnly)

        func mouse(_ type: NSEvent.EventType, at location: NSPoint) throws -> NSEvent {
            try XCTUnwrap(NSEvent.mouseEvent(with: type, location: location, modifierFlags: [], timestamp: 0,
                                            windowNumber: window.windowNumber, context: nil,
                                            eventNumber: 0, clickCount: 1, pressure: 1))
        }
        func contextMenu(for terminal: TerminalViewController) throws -> NSMenu {
            let view = terminal.terminalView
            let point = view.convert(NSPoint(x: view.bounds.midX, y: view.bounds.midY), to: nil)
            return try XCTUnwrap(view.menu(for: mouse(.rightMouseDown, at: point)))
        }
        func chooseContextAction(_ action: TerminalAction, on terminal: TerminalViewController) throws {
            let menu = try contextMenu(for: terminal)
            let item = try XCTUnwrap(menu.items.first { $0.action != nil && $0.tag == action.rawValue })
            XCTAssertTrue(item.isEnabled)
            XCTAssertTrue(app.sendAction(try XCTUnwrap(item.action), to: item.target, from: item))
        }
        let first = active.uuid
        let initialContext = try contextMenu(for: active)
        XCTAssertNotNil(initialContext.items.first { $0.tag == TerminalAction.copyAsHTML.rawValue })
        XCTAssertFalse(initialContext.items.contains { $0.tag == TerminalAction.close.rawValue })
        let link = "https://example.com/tilix"
        cursorView.feed(text: "\u{1B}[H\u{1B}]8;;\(link)\u{7}Milix\u{1B}]8;;\u{7}")
        let linkPoint = cursorView.convert(NSPoint(x: 2, y: cursorView.bounds.maxY - 2), to: nil)
        let linkMenu = try XCTUnwrap(cursorView.menu(for: mouse(.rightMouseDown, at: linkPoint)))
        XCTAssertEqual(linkMenu.items.first?.title, UIStrings.text("Open Link"))
        let copyAddress = try XCTUnwrap(linkMenu.items.first { $0.title == UIStrings.text("Copy Link Address") })
        XCTAssertTrue(app.sendAction(try XCTUnwrap(copyAddress.action), to: copyAddress.target, from: copyAddress))
        ownedChangeCount = pasteboard.changeCount
        XCTAssertEqual(pasteboard.string(forType: .string), link)
        settings.terminalTitleStyle = .none
        XCTAssertNotNil(try contextMenu(for: active).items.first { $0.tag == TerminalAction.close.rawValue })
        settings.terminalTitleStyle = .normal
        try chooseContextAction(.splitRight, on: active)
        let second = try XCTUnwrap(session.activeTerminal)
        session.focus(uuid: first)
        try chooseContextAction(.splitDown, on: second)
        let third = try XCTUnwrap(session.activeTerminal)
        XCTAssertEqual(session.terminalUUIDs(), [first, second.uuid, third.uuid])
        XCTAssertTrue(second.isRunning)
        XCTAssertTrue(third.isRunning)
        let frames = session.layoutView.paneFrames
        XCTAssertLessThan(try XCTUnwrap(frames[first]?.midX), try XCTUnwrap(frames[second.uuid]?.midX))
        XCTAssertLessThan(try XCTUnwrap(frames[second.uuid]?.midY), try XCTUnwrap(frames[third.uuid]?.midY))
        session.focusDirection(.up)
        XCTAssertTrue(session.activeTerminal === second)
        XCTAssertTrue(window.firstResponder === second.terminalView)
        session.focusDirection(.left)
        XCTAssertTrue(session.activeTerminal === active)
        session.resize(uuid: first, direction: .right, delta: 50)
        XCTAssertGreaterThan(try XCTUnwrap(session.layoutView.paneFrames[first]?.width), try XCTUnwrap(frames[first]?.width))
        let rootHandle = try XCTUnwrap(session.layoutView.subviews.compactMap { $0 as? SessionSplitHandleView }
            .first { $0.orientation == .horizontal })
        let pointer = rootHandle.convert(NSPoint(x: rootHandle.bounds.midX, y: rootHandle.bounds.midY), to: nil)
        let beforeDrag = try XCTUnwrap(session.layoutView.paneFrames[first]?.width)
        rootHandle.mouseDown(with: try mouse(.leftMouseDown, at: pointer))
        rootHandle.mouseDragged(with: try mouse(.leftMouseDragged, at: NSPoint(x: pointer.x + 25, y: pointer.y)))
        XCTAssertGreaterThan(try XCTUnwrap(session.layoutView.paneFrames[first]?.width), beforeDrag)

        let sync = try XCTUnwrap(appWindow.toolbarActionsMenu().items.first {
            $0.representedObject as? String == "session-synchronize-input"
        })
        let thirdChrome = try XCTUnwrap(third.view as? TerminalChromeView)
        let participation = thirdChrome.synchronizeInputButton
        XCTAssertTrue(participation.isHidden)
        XCTAssertEqual(sync.state, .off)
        XCTAssertTrue(app.sendAction(try XCTUnwrap(sync.action), to: sync.target, from: sync))
        XCTAssertTrue(session.synchronizeInput)
        XCTAssertFalse(participation.isHidden)
        XCTAssertEqual(participation.state, .on)
        XCTAssertEqual(participation.title, "✓")
        let participatingIcon = try XCTUnwrap(participation.image)
        thirdChrome.layoutSubtreeIfNeeded()
        let participationPoint = participation.convert(NSPoint(x: participation.bounds.midX, y: participation.bounds.midY),
                                                       to: thirdChrome.dragHeader.superview)
        XCTAssertTrue(thirdChrome.dragHeader.hitTest(participationPoint) === participation)
        participation.performClick(nil)
        XCTAssertFalse(third.synchronizeInputOverride)
        XCTAssertEqual(participation.state, .off)
        XCTAssertEqual(participation.title, "−")
        XCTAssertFalse(try XCTUnwrap(participation.image) === participatingIcon)
        XCTAssertTrue(window.firstResponder === active.terminalView)
        let sharedOutput = folder.appendingPathComponent("synchronized")
        type("print -r -- $TILIX_ID >> '" + sharedOutput.path + "'")
        XCTAssertTrue(waitFor {
            let ids = (try? String(contentsOf: sharedOutput, encoding: .utf8))?.split(whereSeparator: \.isNewline).map(String.init)
            return ids?.count == 2 && Set(ids ?? []) == [first, second.uuid]
        })
        session.synchronizeInput = false
        XCTAssertTrue(participation.isHidden)
        session.synchronizeInput = true
        XCTAssertEqual(participation.state, .off)
        participation.performClick(nil)
        XCTAssertTrue(third.synchronizeInputOverride)
        XCTAssertEqual(participation.title, "✓")
        let numberOutput = folder.appendingPathComponent("synchronized-numbers")
        terminal.insertText("printf '%s\\n' ", replacementRange: NSRange(location: NSNotFound, length: 0))
        active.perform(.insertNumber)
        type(" >> '\(numberOutput.path)'")
        XCTAssertTrue(waitFor {
            let numbers = (try? String(contentsOf: numberOutput, encoding: .utf8))?.split(whereSeparator: \.isNewline)
            return numbers?.map(String.init).sorted() == ["1", "2", "3"]
        })
        session.synchronizeInput = false
        var opaqueProfile = profiles.createProfile(name: "Opaque")
        opaqueProfile.backgroundTransparencyPercent = 0
        try profiles.update(opaqueProfile, id: opaqueProfile.id)
        second.selectProfile(id: opaqueProfile.id)
        third.selectProfile(id: opaqueProfile.id)
        settings.enableTransparency = true
        XCTAssertFalse(window.isOpaque)
        XCTAssertEqual(window.backgroundColor, .clear)
        XCTAssertEqual(second.backgroundOpacity, 1)
        XCTAssertEqual(active.backgroundOpacity, 0.7, accuracy: 0.001)
        session.maximizeTerminal(uuid: second.uuid)
        XCTAssertTrue(window.isOpaque)
        XCTAssertEqual(session.layoutView.paneFrames.count, 1)
        XCTAssertTrue(active.isRunning)
        session.maximizeTerminal(uuid: nil)
        XCTAssertEqual(session.layoutView.paneFrames.count, 3)
        XCTAssertFalse(window.isOpaque)
        third.perform(.close)
        XCTAssertEqual(session.layoutView.paneFrames.count, 2)
        XCTAssertFalse(third.isRunning)
        XCTAssertTrue(active.isRunning)
        XCTAssertTrue(second.isRunning)
        XCTAssertTrue(active.isRunning)
        window.performClose(nil)
        XCTAssertFalse(window.isVisible)
        XCTAssertFalse(active.isRunning)
        XCTAssertFalse(second.isRunning)
        XCTAssertTrue(host.applicationShouldTerminateAfterLastWindowClosed(app))
    }

    @MainActor
    func testProfileEraseKeysSendConfiguredBytesToLivePTY() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TILIX_RUN_APPKIT_SMOKE"] == "1")
        _ = NSApplication.shared
        let paths = PathConfiguration.current
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        PathConfiguration.current = PathConfiguration(applicationSupport: folder)
        defer { PathConfiguration.current = paths; try? FileManager.default.removeItem(at: folder) }
        let suite = "Milix.EraseKeys." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = AppSettings(defaults: defaults)
        let profiles = ProfileStore()
        var profile = profiles.profile(id: profiles.defaultProfileID)
        profile.backspaceBinding = .asciiBackspace
        profile.deleteBinding = .tty
        try profiles.update(profile, id: profile.id)
        let engine = SwiftTermEngine()
        let controller = TerminalViewController(engine: engine, profiles: profiles, settings: settings)
        let window = NSWindow(contentRect: .init(x: 0, y: 0, width: 720, height: 390),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.contentViewController = controller
        if let screen = try AppKitSmokeDisplay.selected() { window.keepOnScreen(screen) }
        window.orderFrontRegardless()
        XCTAssertTrue(window.makeFirstResponder(controller.terminalView))
        defer { controller.terminate(); window.orderOut(nil) }
        try AppKitSmokeDisplay.assertPlacement(window)
        controller.overrideCommand = #"/bin/zsh -f -c 'stty raw -echo erase ^A; printf "erase-ready\r\n"; /usr/bin/od -An -tx1 -N7; read line'"#
        try controller.start(workingDirectory: folder.path)
        let shortcuts = ShortcutManager(settings: settings, profiles: profiles) { nil }
        func output() -> String { String(decoding: engine.scrollbackData(), as: UTF8.self) }
        XCTAssertTrue(waitFor { output().contains("erase-ready") })
        func key(_ code: UInt16, _ characters: String, modifiers: NSEvent.ModifierFlags = []) throws -> NSEvent {
            try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0,
                                          windowNumber: window.windowNumber, context: nil,
                                          characters: characters, charactersIgnoringModifiers: characters,
                                          isARepeat: false, keyCode: code))
        }
        let backward = try key(51, "\u{7F}")
        let forward = try key(117, "\u{F728}")
        XCTAssertNil(shortcuts.handleKeyEvent(backward))
        XCTAssertNil(shortcuts.handleKeyEvent(forward))
        profile.backspaceBinding = .auto
        profile.deleteBinding = .auto
        try profiles.update(profile, id: profile.id)
        XCTAssertNil(shortcuts.handleKeyEvent(backward))
        XCTAssertNil(shortcuts.handleKeyEvent(forward))
        XCTAssertNotNil(shortcuts.handleKeyEvent(try key(51, "\u{7F}", modifiers: .option)))
        XCTAssertTrue(waitFor { output().contains("08  01  01  1b  5b  33  7e") }, output())
    }

    @MainActor
    func testUnlimitedScrollbackGrowsAndSurvivesReflow() throws {
        _ = NSApplication.shared
        let engine = SwiftTermEngine()
        let view = try XCTUnwrap(engine.view as? TerminalView)
        engine.setSize(columns: 80, rows: 24)
        engine.setScrollbackLines(0)
        let terminal = view.getTerminal()
        let initialCapacity = terminal.options.scrollback
        XCTAssertLessThanOrEqual(initialCapacity, 4096)
        var output = "earliest marker\r\n"
        for index in 0..<4_500 {
            output += "row \(index) " + String(repeating: "x", count: 60) + "\r\n"
        }
        view.feed(text: output)
        XCTAssertGreaterThan(terminal.options.scrollback, initialCapacity)
        XCTAssertEqual(terminal.buffer.totalLinesTrimmed, 0)
        XCTAssertTrue(String(decoding: engine.scrollbackData(), as: UTF8.self).contains("earliest marker"))

        let normalCapacity = terminal.options.scrollback
        view.feed(text: "\u{1B}[?1049h" + String(repeating: "alternate\r\n", count: 200) + "\u{1B}[?1049l")
        XCTAssertEqual(terminal.options.scrollback, normalCapacity)

        engine.setSize(columns: 24, rows: 18)
        XCTAssertTrue(String(decoding: engine.scrollbackData(), as: UTF8.self).contains("earliest marker"))
        XCTAssertEqual(terminal.buffer.totalLinesTrimmed, 0)

        view.feed(text: String(repeating: "line\r\n", count: 101_000))
        XCTAssertGreaterThan(terminal.options.scrollback, 100_000)
        XCTAssertEqual(terminal.buffer.totalLinesTrimmed, 0)
        XCTAssertNotNil(terminal.getScrollInvariantLine(row: 0))
        XCTAssertTrue(String(decoding: engine.scrollbackData(), as: UTF8.self).contains("earliest marker"))

        engine.setScrollbackLines(50)
        XCTAssertEqual(terminal.options.scrollback, 50)
        XCTAssertFalse(String(decoding: engine.scrollbackData(), as: UTF8.self).contains("earliest marker"))
    }

    @MainActor
    func testPrematureZeroExitReportWaitsForActualChildStatus() throws {
        var pid: pid_t = 0
        var descriptors: [Int32] = [-1, -1]
        try XCTSkipUnless(pipe(&descriptors) == 0)
        defer { descriptors.filter { $0 >= 0 }.forEach { _ = close($0) } }
        var actions: posix_spawn_file_actions_t?
        XCTAssertEqual(posix_spawn_file_actions_init(&actions), 0)
        defer { posix_spawn_file_actions_destroy(&actions) }
        XCTAssertEqual(posix_spawn_file_actions_adddup2(&actions, descriptors[0], STDIN_FILENO), 0)
        XCTAssertEqual(posix_spawn_file_actions_addclose(&actions, descriptors[1]), 0)
        let arguments = ["/bin/sh", "-c", "read line; exit 9"].map { $0.withCString { strdup($0) } }
        defer { arguments.forEach { free($0) } }
        var argv = arguments + [nil]
        var environment: [UnsafeMutablePointer<CChar>?] = [nil]
        XCTAssertEqual(posix_spawn(&pid, "/bin/sh", &actions, nil, &argv, &environment), 0)
        guard pid > 0 else { return }
        var status: Int32?
        SwiftTermEngine.confirmZeroExit(pid: pid) { status = $0 }
        XCTAssertNil(status)
        close(descriptors[1])
        descriptors[1] = -1
        XCTAssertTrue(waitFor { status != nil })
        XCTAssertEqual(status, 9)
    }

    @MainActor
    func testExitActionsInRealPTY() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TILIX_RUN_APPKIT_SMOKE"] == "1")
        _ = NSApplication.shared
        let paths = PathConfiguration.current
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        PathConfiguration.current = PathConfiguration(applicationSupport: folder)
        defer {
            PathConfiguration.current = paths
            try? FileManager.default.removeItem(at: folder)
        }

        let profiles = ProfileStore()
        let id = profiles.defaultProfileID
        func make(_ action: ExitAction, command: String) throws -> TerminalViewController {
            var profile = profiles.profile(id: id)
            profile.exitAction = action
            try profiles.update(profile, id: id)
            let state = TerminalState(uuid: "saved-id", profileID: id, directory: folder.path, overrideCommand: command)
            return TerminalViewController(state: state, profiles: profiles)
        }

        do {
            let delegate = ExitRecorder()
            let close = try make(.close, command: "/bin/zsh -f -c 'exit 9'")
            close.delegate = delegate
            try close.start()
            XCTAssertTrue(waitFor { delegate.closeCount == 1 })
            XCTAssertEqual(delegate.statuses, ["9"])
            XCTAssertFalse(close.isRunning)
        }

        do {
            let held = try make(.hold, command: "/bin/zsh -f -c 'exit 7'")
            try held.start()
            XCTAssertTrue(waitFor { held.exitMessage == UIStrings.format("Process exited with status %d", 7) })
            XCTAssertFalse(held.isRunning)
            XCTAssertEqual(held.snapshot().uuid, "saved-id")
            XCTAssertEqual(held.snapshot().directory, folder.path)
            held.overrideCommand = "/bin/zsh -f -c 'exit 12'"
            held.relaunch()
            XCTAssertTrue(waitFor { held.exitMessage == UIStrings.format("Process exited with status %d", 12) })
            held.overrideCommand = "/bin/zsh -f -c 'exit 0'"
            held.relaunch()
            XCTAssertTrue(waitFor { held.exitMessage == UIStrings.format("Process exited with status %d", 0) })
        }

        do {
            let marker = folder.appendingPathComponent("restart-marker")
            let command = "/bin/zsh -f -c 'if [[ -f restart-marker ]]; then print restarted > restart-marker; read value; else touch restart-marker; exit 3; fi'"
            let restarting = try make(.restart, command: command)
            try restarting.start()
            XCTAssertTrue(waitFor { (try? String(contentsOf: marker, encoding: .utf8)) == "restarted\n" })
            XCTAssertTrue(restarting.isRunning)
            restarting.terminate()
            XCTAssertFalse(restarting.isRunning)
        }

        do {
            let delegate = ExitRecorder()
            let pending = try make(.restart, command: "/bin/zsh -f -c 'exit 5'")
            pending.delegate = delegate
            try pending.start()
            XCTAssertTrue(waitFor { delegate.statuses == ["5"] })
            pending.perform(.close)
            RunLoop.main.run(until: Date().addingTimeInterval(0.35))
            XCTAssertEqual(delegate.closeCount, 1)
            XCTAssertEqual(delegate.statuses, ["5"])
            XCTAssertFalse(pending.isRunning)
        }
    }

    private final class ExitRecorder: TerminalDelegate {
        var closeCount = 0
        var statuses: [String] = []

        func terminalRequestClose(_ terminal: TerminalViewController) { closeCount += 1 }
        func terminalDidChangeTitle(_ terminal: TerminalViewController) {}
        func terminalNotifyProcessComplete(_ terminal: TerminalViewController, summary: String, body: String) {
            statuses.append(body)
        }
    }

    private func waitFor(_ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(4)
        repeat {
            if condition() { return true }
            RunLoop.main.run(until: Date().addingTimeInterval(0.04))
        } while Date() < deadline
        return false
    }
}

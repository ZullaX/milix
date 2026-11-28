import AppKit
import SwiftTerm
import XCTest
@testable import Milix
@testable import MilixCore

final class M12ParityTests: XCTestCase {
    func testAutomaticProfileRulesMatchIdentityAndDirectoryComponents() {
        func matches(_ rule: String, directory: String = "/srv/team/project") -> Bool {
            AutomaticProfileSwitcher.matches(rule, username: "alice", hostname: "build", directory: directory)
        }
        XCTAssertTrue(matches("alice@build:/srv/team"))
        XCTAssertTrue(matches("alice@"))
        XCTAssertTrue(matches("@build"))
        XCTAssertTrue(matches(":/srv/team"))
        XCTAssertFalse(matches(":/srv/tea"))
        XCTAssertFalse(matches("bob@build:/srv/team"))
        XCTAssertFalse(matches("alice@other"))
        XCTAssertFalse(matches(""))
        XCTAssertTrue(matches(":~/Documents", directory: NSHomeDirectory() + "/Documents/work"))
    }

    func testTriggersUseCSVAndIgnorePreviouslyProcessedText() {
        let engine = TriggerEngine(entries: [
            #""build,([0-9]+)",UpdateBadge,"Run $1""#,
            #""build,([0-9]+)",UpdateTitle,"Build $0 / $-1""#,
            #"invalid[,UpdateTitle,ignored"#
        ])
        let matches = engine.matches(in: "build,41\nbuild,42\n", after: "build,41\n".utf16.count)
        XCTAssertEqual(matches.map(\.action), [.badge, .title])
        XCTAssertEqual(matches.map { $0.substitute($0.template) }, ["Run 42", "Build build,42 / build,42"])
    }

    func testTriggerBatchIncludesAllMatchesInOutputOrder() {
        let engine = TriggerEngine(entries: [
            #"^event ([0-9]+)$,UpdateTitle,$1"#,
            #"^event ([0-9]+)$,UpdateBadge,$1"#
        ])
        let text = (1...120).map { "event \($0)\n" }.joined()
        let matches = engine.matches(in: text, after: 0)
        XCTAssertEqual(matches.map(\.action), Array(repeating: [.title, .badge], count: 120).flatMap { $0 })
        XCTAssertEqual(matches.map { $0.substitute($0.template) }, (1...120).flatMap { [String($0), String($0)] })
    }

    func testMultilineTriggersKeepContextAcrossTheCursorBoundary() {
        let engine = TriggerEngine(entries: [
            #"^begin\nstatus:([0-9]+)$,UpdateBadge,Build $1"#,
            #"(?s)^begin.*status:([0-9]+)\n.*,UpdateTitle,Result $1"#
        ])
        let text = "begin\nstatus:42\n"
        let matches = engine.matches(in: text, after: "begin\nsta".utf16.count)
        XCTAssertEqual(matches.map { $0.substitute($0.template) }, ["Build 42", "Result 42"])
        XCTAssertTrue(engine.matches(in: text, after: text.utf16.count).isEmpty)
    }

    func testEnglishAndRussianResourcesHaveMenuAndPreferencesStrings() {
        XCTAssertEqual(UIStrings.text("New Session", language: "en"), "New Session")
        XCTAssertEqual(UIStrings.text("New Session", language: "ru"), "Новый сеанс")
        XCTAssertEqual(UIStrings.text("Badge position", language: "ru"), "Положение метки")
        XCTAssertEqual(UIStrings.text("Triggers", language: "ru"), "Триггеры")
        XCTAssertEqual(UIStrings.text("Synchronize Input", language: "ru"), "Синхронизировать ввод")
        XCTAssertEqual(UIStrings.text("Read Only", language: "ru"), "Только чтение")
        XCTAssertEqual(UIStrings.text("An untranslated control", language: "ru"), "An untranslated control")
    }

    func testSilenceNotificationUsesRussianPluralForms() {
        XCTAssertEqual(UIStrings.silenceMessage(seconds: 1, language: "ru"), "Время без вывода — 1 секунда.")
        XCTAssertEqual(UIStrings.silenceMessage(seconds: 2, language: "ru"), "Время без вывода — 2 секунды.")
        XCTAssertEqual(UIStrings.silenceMessage(seconds: 5, language: "ru"), "Время без вывода — 5 секунд.")
        XCTAssertEqual(UIStrings.silenceMessage(seconds: 1, language: "en"), "No output for 1 second.")
    }

    @MainActor
    func testLiveOSC7SwitchesProfileAndTriggerRendersBadgeWithoutRestart() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TILIX_RUN_APPKIT_SMOKE"] == "1")
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let previous = PathConfiguration.current
        PathConfiguration.current = PathConfiguration(applicationSupport: folder)
        let suite = "Milix.Tests.M12." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer {
            defaults.removePersistentDomain(forName: suite)
            PathConfiguration.current = previous
            try? FileManager.default.removeItem(at: folder)
        }
        let app = NSApplication.shared
        let settings = AppSettings(defaults: defaults)
        settings.useTabs = true
        settings.appTitle = "${username}@${hostname} ${directory}"
        settings.sessionName = "${hostname} ${directory}"
        settings.triggers = [
            #"^build-start\nbuild:([0-9]+)$,UpdateBadge,Build $1"#,
            #"^build:42$,PlayBell,"#,
            #"^STATE local (.+)$,UpdateState,hostname=;directory=$1"#,
            #"^(?:Overwritten|alt-only)$,UpdateTitle,Unexpected trigger"#
        ]
        let store = ProfileStore()
        var automatic = store.createProfile(name: "Build")
        automatic.automaticSwitch = ["build.invalid:/srv/build"]
        automatic.terminalBell = .icon
        automatic.badgeColorSet = true
        automatic.badgeColor = "#AE3412"
        automatic.badgePosition = .southwest
        automatic.badgeUseSystemFont = false
        automatic.badgeFont = "Menlo 19"
        automatic.useThemeColors = false
        automatic.foregroundColor = "#123456"
        try store.update(automatic, id: automatic.id)
        XCTAssertEqual(store.findProfileID(username: "", hostname: "build.invalid", directory: "/srv/build/sub"), automatic.id)
        let host = MilixApp(profiles: store, settings: settings, preferredScreen: try AppKitSmokeDisplay.selected())
        host.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        defer { host.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification)) }
        let controller = try XCTUnwrap(host.appWindow)
        let window = try XCTUnwrap(controller.window)
        let session = try XCTUnwrap(controller.activeSession)
        let terminal = try XCTUnwrap(session.activeTerminal)
        let chrome = try XCTUnwrap(terminal.view as? TerminalChromeView)
        let badge = chrome.badgeOverlay
        let input = try XCTUnwrap(terminal.terminalView as? NSTextInputClient)
        try AppKitSmokeDisplay.assertPlacement(window)
        terminal.overrideTitle = "Fixed prompt"
        let initialColor = (terminal.terminalView as? TerminalView)?.nativeForegroundColor
        let inheritedDirectory = folder.appendingPathComponent("trigger directory", isDirectory: true)
        try FileManager.default.createDirectory(at: inheritedDirectory, withIntermediateDirectories: true)
        let localUpdate = "printf '\\033]7;file://localhost%s\\007' " + Bookmark.quote(folder.path) + "; "
        input.insertText(localUpdate + #"printf '\033]7;file://alice@build.invalid/srv/build/sub\007'; printf 'build-start\n'; sleep 0.1; printf '\033[?1049halt-only\n'; sleep 0.1; printf '\033[?1049l'; printf 'Overwritten\r\033[Kbuild:42\n'; read _; printf 'STATE local %s\n' "# + Bookmark.quote(inheritedDirectory.path) + "; read _\r",
                         replacementRange: NSRange(location: NSNotFound, length: 0))
        let deadline = Date().addingTimeInterval(4)
        while Date() < deadline && (terminal.profileID != automatic.id || badge.label.stringValue != "Build 42") {
            RunLoop.main.run(until: Date().addingTimeInterval(0.03))
        }
        XCTAssertEqual(terminal.profileID, automatic.id)
        XCTAssertTrue(session.activeTerminal === terminal)
        XCTAssertTrue(terminal.isRunning)
        XCTAssertNotEqual((terminal.terminalView as? TerminalView)?.nativeForegroundColor, initialColor)
        XCTAssertFalse(badge.isHidden)
        XCTAssertEqual(badge.label.stringValue, "Build 42")
        XCTAssertTrue(chrome.bellIndicator.isHidden)
        XCTAssertEqual(badge.label.font?.pointSize, 19)
        XCTAssertEqual(badge.label.textColor?.usingColorSpace(.sRGB)?.redComponent ?? 0, 174.0 / 255, accuracy: 0.001)
        window.contentView?.layoutSubtreeIfNeeded()
        XCTAssertEqual(badge.label.alignmentRect(forFrame: badge.label.frame).minX, badge.bounds.minX, accuracy: 1)
        XCTAssertEqual(badge.label.alignmentRect(forFrame: badge.label.frame).minY, badge.bounds.minY, accuracy: 1)
        XCTAssertNil(badge.hitTest(.zero))
        XCTAssertEqual(terminal.terminalTitle, "Fixed prompt")
        XCTAssertEqual(window.title, "alice@build.invalid /srv/build/sub")
        func tabTitles(in view: NSView) -> [String] {
            (view as? NSButton).map { [$0.title] } ?? view.subviews.flatMap(tabTitles)
        }
        XCTAssertTrue(tabTitles(in: controller.tabs).contains("build.invalid /srv/build/sub"))
        XCTAssertEqual(terminal.currentDirectory, "/srv/build/sub")
        XCTAssertEqual(terminal.fileBrowserDirectory?.standardizedFileURL, folder.standardizedFileURL)
        XCTAssertEqual(terminal.snapshot().directory, folder.path)
        session.addTerminal(relativeTo: terminal.uuid, orientation: .horizontal, side: .after)
        let split = try XCTUnwrap(session.activeTerminal)
        XCTAssertFalse(split === terminal)
        XCTAssertTrue(split.isRunning)
        XCTAssertEqual(split.localWorkingDirectory, folder.path)
        XCTAssertFalse(window.title.contains("build.invalid"))
        session.focus(uuid: terminal.uuid)
        XCTAssertEqual(window.title, "alice@build.invalid /srv/build/sub")
        input.insertText("continue\r", replacementRange: NSRange(location: NSNotFound, length: 0))
        let returnDeadline = Date().addingTimeInterval(4)
        while Date() < returnDeadline && terminal.profileID == automatic.id {
            RunLoop.main.run(until: Date().addingTimeInterval(0.03))
        }
        XCTAssertEqual(terminal.profileID, store.defaultProfileID)
        XCTAssertEqual(terminal.currentDirectory, inheritedDirectory.path)
        XCTAssertEqual(terminal.fileBrowserDirectory?.standardizedFileURL, inheritedDirectory.standardizedFileURL)
        XCTAssertEqual(terminal.snapshot().directory, inheritedDirectory.path)
        session.addTerminal(relativeTo: terminal.uuid, orientation: .horizontal, side: .after)
        XCTAssertEqual(session.activeTerminal?.localWorkingDirectory, inheritedDirectory.path)
        XCTAssertEqual(terminal.reportedLocation.hostname, LocalHost.name)
        XCTAssertEqual(terminal.reportedLocation.username, NSUserName())
        window.close()
        XCTAssertFalse(app.windows.contains { $0 === window && $0.isVisible })
    }

    @MainActor
    func testRunProcessTriggerFeedsBothOutputStreamsToLivePTY() throws {
        _ = NSApplication.shared
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let previous = PathConfiguration.current
        PathConfiguration.current = PathConfiguration(applicationSupport: folder)
        let suite = "Milix.Tests.TriggerOutput." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer {
            defaults.removePersistentDomain(forName: suite)
            PathConfiguration.current = previous
            try? FileManager.default.removeItem(at: folder)
        }
        let settings = AppSettings(defaults: defaults)
        settings.triggers = [#"^RUN-TRIGGER$,RunProcess,/bin/sh -c 'printf out; printf err >&2'"#]
        let profiles = ProfileStore()
        let panel = TerminalViewController(state: TerminalState(profileID: profiles.defaultProfileID, directory: folder.path),
                                           profiles: profiles, settings: settings)
        _ = panel.view
        let receipt = folder.appendingPathComponent("trigger-output")
        let shell = #"stty raw -echo; printf 'RUN-TRIGGER\r\n'; exec cat > "# + Bookmark.quote(receipt.path)
        panel.overrideCommand = "/bin/sh -c " + Bookmark.quote(shell)
        try panel.start()
        defer { panel.terminate() }

        let expected = Data("outerr".utf8)
        let deadline = Date().addingTimeInterval(4)
        while Date() < deadline && (try? Data(contentsOf: receipt)) != expected {
            RunLoop.main.run(until: Date().addingTimeInterval(0.03))
        }
        XCTAssertEqual(try Data(contentsOf: receipt), expected)
    }

    @MainActor
    func testBackgroundImageModesPaintAndLeaveInputUntouched() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TILIX_RUN_APPKIT_SMOKE"] == "1")
        let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        defer { try? FileManager.default.removeItem(at: path) }
        let source = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 8, pixelsHigh: 4, bitsPerSample: 8,
                                                  samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                                  bytesPerRow: 0, bitsPerPixel: 0))
        for x in 0..<8 { for y in 0..<4 { source.setColor(NSColor(deviceRed: 1, green: 0, blue: 0, alpha: 1), atX: x, y: y) } }
        try XCTUnwrap(source.representation(using: .png, properties: [:])).write(to: path)
        let view = TerminalBackgroundView(frame: .init(x: 0, y: 0, width: 40, height: 40))
        let window = NSWindow(contentRect: view.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = view
        if let screen = try AppKitSmokeDisplay.selected() { window.keepOnScreen(screen) }
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }
        for mode in BackgroundImageMode.allCases {
            view.display(path: path.path, mode: mode, scale: .nearest)
            XCTAssertFalse(view.isHidden)
            XCTAssertNil(view.hitTest(.zero))
            let bitmap = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 40, pixelsHigh: 40, bitsPerSample: 8,
                                                       samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                                       bytesPerRow: 0, bitsPerPixel: 0))
            let context = try XCTUnwrap(NSGraphicsContext(bitmapImageRep: bitmap))
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = context
            view.draw(view.bounds)
            NSGraphicsContext.restoreGraphicsState()
            let center = bitmap.colorAt(x: bitmap.pixelsWide / 2, y: bitmap.pixelsHigh / 2)?.usingColorSpace(.deviceRGB)
            XCTAssertGreaterThan(center?.redComponent ?? 0, 0.9, mode.rawValue)
            XCTAssertLessThan(center?.greenComponent ?? 1, 0.1, mode.rawValue)
        }
        view.display(path: "", mode: .scale, scale: .bilinear)
        XCTAssertTrue(view.isHidden)
    }

    @MainActor
    func testTwentyPTYsAreReleasedWhenTheirSessionsClose() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TILIX_RUN_APPKIT_SMOKE"] == "1")
        final class Reference {
            weak var terminal: TerminalViewController?
            init(_ terminal: TerminalViewController) { self.terminal = terminal }
        }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let previous = PathConfiguration.current
        PathConfiguration.current = PathConfiguration(applicationSupport: folder)
        let suite = "Milix.Tests.Stress." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer {
            defaults.removePersistentDomain(forName: suite)
            PathConfiguration.current = previous
            try? FileManager.default.removeItem(at: folder)
        }
        let settings = AppSettings(defaults: defaults)
        settings.closeWithLastSession = true
        settings.promptOnCloseProcess = false
        let profiles = ProfileStore()
        let controller = AppWindowController(profiles: profiles, settings: settings,
                                             preferredScreen: try AppKitSmokeDisplay.selected())
        controller.launch(createDefaultSession: false)
        let window = try XCTUnwrap(controller.window)
        defer { window.close() }
        try AppKitSmokeDisplay.assertPlacement(window)
        var references: [Reference] = []
        var shellPIDs: [pid_t] = []
        for _ in 0..<20 {
            try autoreleasepool {
                let session = controller.createSession(profileID: profiles.defaultProfileID, workingDirectory: nil)
                let terminal = try XCTUnwrap(session.activeTerminal)
                XCTAssertTrue(terminal.isRunning)
                references.append(Reference(terminal))
                let view = try XCTUnwrap(terminal.terminalView as? LocalProcessTerminalView)
                let pid = try XCTUnwrap(view.process?.shellPid)
                XCTAssertGreaterThan(pid, 0)
                if pid > 0 { shellPIDs.append(pid) }
            }
        }
        XCTAssertEqual(controller.sessions.count, 20)
        autoreleasepool {
            for id in controller.sessions.map(\.uuid) { controller.closeSession(uuid: id) }
        }
        let deadline = Date().addingTimeInterval(3)
        while Date() < deadline && (references.contains(where: { $0.terminal != nil }) || shellPIDs.contains(where: { kill($0, 0) == 0 })) {
            RunLoop.main.run(until: Date().addingTimeInterval(0.03))
        }
        XCTAssertTrue(controller.sessions.isEmpty)
        XCTAssertTrue(references.allSatisfy { $0.terminal == nil }, "All 20 terminal controllers should be released")
        XCTAssertEqual(shellPIDs.count, 20)
        XCTAssertFalse(shellPIDs.contains { kill($0, 0) == 0 }, "Closed terminal shells should be reaped")
    }
}

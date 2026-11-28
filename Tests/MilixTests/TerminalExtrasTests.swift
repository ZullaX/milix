import AppKit
import SwiftTerm
import XCTest
@testable import Milix
@testable import MilixCore

final class TerminalExtrasTests: XCTestCase {
    func testPasteTransformationPreservesEndingsAndExpandsTabStops() {
        let input = "#ab\tZ  \r\n#x\tY\r\n"
        XCTAssertEqual(AdvancedPasteTransformer().transform(input), input)
        let transformer = AdvancedPasteTransformer(normalizeLineEndings: true, tabWidth: 4,
                                                   stripFirstCharacter: true, stripTrailingWhitespace: true)
        XCTAssertEqual(transformer.transform(input), "ab  Z\nx   Y\n")
        XCTAssertEqual(transformer.transform("#standalone\r"), "standalone\n")
    }

    func testPlainPasteStripsOnlyLeadingPromptMarkerAndFinalWhitespace() {
        let prepare = { AdvancedPasteTransformer.plainText($0, stripPromptMarker: true, stripTrailingWhitespace: true) }
        XCTAssertEqual(prepare("echo  \r\n#second  \r\n"), "echo  \r\n#second")
        XCTAssertEqual(prepare("$echo  \n$second  "), "echo  \n$second")
        XCTAssertEqual(prepare("#echo"), "echo")
        XCTAssertEqual(prepare("  $echo   "), "  $echo")
    }

    func testBareTerminalLinksUseTilixSchemesAndExcludeTrailingPunctuation() {
        let line = "See www.example.com. Also ftp.example.org/files, or write www.ops@example.net. See (man:printf(3)), webcal://example.net/events. and sip:ops@example.net. Write to ops@[1.2.3.4] or ops@[dead::beef]."
        for (address, url) in [
            ("www.example.com", "http://www.example.com"),
            ("ftp.example.org/files", "http://ftp.example.org/files"),
            ("www.ops@example.net", "mailto:www.ops@example.net"),
            ("man:printf(3)", "man:printf(3)"),
            ("webcal://example.net/events", "webcal://example.net/events"),
            ("sip:ops@example.net", "sip:ops@example.net"),
            ("ops@[1.2.3.4]", "mailto:ops@[1.2.3.4]"),
            ("ops@[dead::beef]", "mailto:ops@[dead::beef]")
        ] {
            let offset = (line as NSString).range(of: address).location
            let link = HyperlinkCoordinator.supplementalLink(in: line, offset: offset)
            XCTAssertEqual(link?.address, address)
            XCTAssertEqual(link?.url, url)
            XCTAssertNil(HyperlinkCoordinator.supplementalLink(in: line, offset: offset + address.utf16.count))
        }
        XCTAssertNil(HyperlinkCoordinator.supplementalLink(in: "https://www.example.com", offset: 9))
        XCTAssertNil(HyperlinkCoordinator.supplementalLink(in: "ops@[1.2.3.456]", offset: 0))
        XCTAssertNil(HyperlinkCoordinator.supplementalLink(in: "ops@[de:ad::be:ef::]", offset: 0))
    }

    func testLocalTerminalFileLinksDropAuthorityWithoutDecodingPathTwice() {
        let encodedPath = "/tmp/space%20and%2520.txt"
        var opened: [URL] = []
        func openURL(_ url: URL) -> Bool { opened.append(url); return true }
        XCTAssertTrue(HyperlinkCoordinator.open("file:\(encodedPath)", openURL: openURL))
        for host in ["", "localhost", LocalHost.name.uppercased()] {
            XCTAssertTrue(HyperlinkCoordinator.open("file://\(host)\(encodedPath)", openURL: openURL))
        }
        XCTAssertEqual(opened.map(\.absoluteString), Array(repeating: "file://\(encodedPath)", count: 4))
        XCTAssertEqual(opened.map(\.path), Array(repeating: "/tmp/space and%20.txt", count: 4))
        XCTAssertFalse(HyperlinkCoordinator.open("file://remote.invalid\(encodedPath)", openURL: openURL))
        for invalid in ["file:relative/path", "file:////tmp/path", "file://localhost"] {
            XCTAssertFalse(HyperlinkCoordinator.open(invalid, openURL: openURL))
        }
        XCTAssertEqual(opened.count, 4)
    }

    @MainActor
    func testRemoteTerminalFileLinkExplainsWhyItCannotOpen() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TILIX_RUN_APPKIT_SMOKE"] == "1")
        _ = NSApplication.shared
        let engine = SwiftTermEngine()
        let view = try XCTUnwrap(engine.view as? TerminalView)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 720, height: 390),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = view
        if let screen = try AppKitSmokeDisplay.selected() { window.keepOnScreen(screen) }
        window.orderFrontRegardless()
        defer {
            if let sheet = window.attachedSheet { window.endSheet(sheet) }
            window.orderOut(nil)
        }

        try AppKitSmokeDisplay.assertPlacement(window)
        XCTAssertFalse(HyperlinkCoordinator.open("file://remote.invalid/tmp/example", in: window))
        let sheet = try XCTUnwrap(window.attachedSheet)
        XCTAssertFalse(HyperlinkCoordinator.open("file://remote.invalid/tmp/another", in: window))
        XCTAssertTrue(window.attachedSheet === sheet)
    }

    func testTilixHyperlinkCSVAndCaptureSubstitutions() throws {
        let matcher = HyperlinkMatcher(entries: [#""build,([0-9]+)","open https://example.invalid/$1",true"#,
                                                  #"bad-regex[,ignored,false"#])
        let match = try XCTUnwrap(matcher.find(in: "see BUILD,42 now", utf16Offset: 9))
        XCTAssertEqual(match.groups, ["BUILD,42", "42"])
        XCTAssertEqual(match.substitute(in: "$0 $1 $10"), "BUILD,42 42 $10")
        XCTAssertNil(matcher.find(in: "see BUILD,42 now", utf16Offset: 0))

        let pcre = HyperlinkMatcher(entries: [#"(?<=🙂)foo\K(bar)(?:-(x))?,open $1 $2,false"#])
        let line = "🙂foobar-x 🙂foobar" as NSString
        let first = pcre.find(in: line as String, utf16Offset: line.range(of: "bar-x").location)
        XCTAssertEqual(first?.groups, ["bar-x", "bar", "x"])
        let last = pcre.find(in: line as String, utf16Offset: line.range(of: "bar", options: .backwards).location)
        XCTAssertEqual(last?.groups, ["bar", "bar", ""])
        XCTAssertNil(pcre.find(in: line as String, utf16Offset: line.range(of: "foo").location))
    }

    func testBookmarkTreeReadsTilixJSONAndPersistsEditsAcrossManagers() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let file = folder.appendingPathComponent("bookmarks.json")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let fixture = Data("""
        {"type":"FOLDER","name":"Root","list":[{"type":"FOLDER","name":"Work","list":[
        {"type":"PATH","name":"Logs","path":"/tmp/my logs"},
        {"type":"REMOTE","name":"SSH","host":"server","port":2222,"user":"me","params":"-v","protocolType":"SSH","command":"echo hi"}]}]}
        """.utf8)
        try fixture.write(to: file)
        let manager = BookmarkManager(file: file)
        XCTAssertEqual(try manager.load().list?.first?.list?.first?.terminalCommand, "cd -- '/tmp/my logs'")
        let added = Bookmark(type: .command, name: "Build", command: "swift build")
        try manager.add(added, in: [0])
        try manager.replace(at: [0, 0], with: Bookmark(type: .path, name: "New logs", path: "/var/log"))
        try manager.remove(at: [0, 1])
        let reopened = try BookmarkManager(file: file).load()
        XCTAssertEqual(reopened.list?.first?.list?.map(\.name), ["New logs", "Build"])
        XCTAssertEqual(reopened.list?.first?.list?.last, added)
    }

    func testKeychainGenericPasswordRoundTrip() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TILIX_RUN_KEYCHAIN_SMOKE"] == "1")
        let store = PasswordStore(service: "Milix.Tests." + UUID().uuidString)
        let account = "demo"
        defer { try? store.delete(account: account) }
        try store.save(account: account, password: UUID().uuidString)
        XCTAssertEqual(try store.listAccounts(), [account])
        let changed = UUID().uuidString
        try store.save(account: account, password: changed)
        XCTAssertTrue(try store.load(account: account) == changed)
        try store.delete(account: account)
        XCTAssertNil(try store.load(account: account))
    }

    @MainActor
    func testKeychainPickerInsertsIntoPTYWithoutUsingClipboard() throws {
        let environment = ProcessInfo.processInfo.environment
        try XCTSkipUnless(environment["TILIX_RUN_APPKIT_SMOKE"] == "1" && environment["TILIX_RUN_KEYCHAIN_SMOKE"] == "1")
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let before = PathConfiguration.current
        PathConfiguration.current = PathConfiguration(applicationSupport: folder)
        defer { PathConfiguration.current = before; try? FileManager.default.removeItem(at: folder) }
        let suite = "Milix.Tests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = AppSettings(defaults: defaults)
        settings.passwordIncludeReturn = true
        let credentials = PasswordStore(service: "Milix.Tests." + UUID().uuidString)
        let account = "demo"
        defer { try? credentials.delete(account: account) }
        try credentials.save(account: account, password: "example-placeholder")
        let engine = SwiftTermEngine()
        let controller = TerminalViewController(engine: engine, profiles: ProfileStore(), settings: settings)
        let window = NSWindow(contentRect: .init(x: 0, y: 0, width: 720, height: 390),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.contentViewController = controller
        if let target = try AppKitSmokeDisplay.selected() { window.keepOnScreen(target) }
        window.orderFront(nil)
        try AppKitSmokeDisplay.assertPlacement(window)
        defer { controller.terminate(); window.orderOut(nil) }
        controller.overrideCommand = "/bin/zsh -f -c 'stty -echo; print ready; read -r secret; [[ $secret = example-placeholder ]] && print received'"
        try controller.start(workingDirectory: folder.path)
        func wait(_ condition: () -> Bool) -> Bool {
            let end = Date().addingTimeInterval(4)
            repeat {
                if condition() { return true }
                RunLoop.main.run(until: Date().addingTimeInterval(0.03))
            } while Date() < end
            return false
        }
        func output(_ word: String) -> Bool { String(decoding: engine.scrollbackData(), as: UTF8.self).contains(word) }
        XCTAssertTrue(wait { output("ready") })
        let changeCount = NSPasteboard.general.changeCount
        PasswordPicker.present(in: window, store: credentials, insert: controller.insertPassword)
        let sheet = try XCTUnwrap(window.attachedSheet)
        func insertButton(_ view: NSView) -> NSButton? {
            if let button = view as? NSButton, button.title == UIStrings.text("Insert") { return button }
            return view.subviews.lazy.compactMap(insertButton).first
        }
        try XCTUnwrap(sheet.contentView.flatMap(insertButton)).performClick(nil)
        XCTAssertTrue(wait { output("received") })
        XCTAssertFalse(output("example-placeholder"))
        XCTAssertEqual(NSPasteboard.general.changeCount, changeCount)
    }

    @MainActor
    func testSearchBarValidatesOnEditAndReturnSearchesBackward() throws {
        _ = NSApplication.shared
        let bar = SearchBarView(frame: .zero)
        func descendants(_ view: NSView) -> [NSView] {
            view.subviews.flatMap { [$0] + descendants($0) }
        }
        let views = descendants(bar)
        let field = try XCTUnwrap(views.compactMap { $0 as? NSSearchField }.first)
        let status = try XCTUnwrap(views.compactMap { $0 as? NSTextField }.first { $0 !== field })
        let regex = try XCTUnwrap(views.compactMap { $0 as? NSButton }.first { $0.title == UIStrings.text("Regex") })
        var resets = 0
        var queries: [TerminalSearchQuery] = []
        bar.onCriteriaChange = { resets += 1 }
        bar.onSearch = { queries.append($0); return true }

        regex.state = .on
        field.stringValue = "["
        bar.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: field))
        XCTAssertEqual(status.stringValue, UIStrings.text("Invalid expression"))
        XCTAssertEqual(resets, 1)
        XCTAssertTrue(queries.isEmpty)

        field.stringValue = "needle"
        bar.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: field))
        XCTAssertEqual(status.stringValue, "")
        XCTAssertEqual(resets, 2)
        XCTAssertTrue(bar.control(field, textView: NSTextView(), doCommandBy: #selector(NSResponder.insertNewline(_:))))
        XCTAssertEqual(queries.first?.direction, .backward)
        XCTAssertEqual(queries.first?.text, "needle")

        let word = try XCTUnwrap(views.compactMap { $0 as? NSButton }.first { $0.title == UIStrings.text("Word") })
        field.stringValue = "(*UTF)needle"
        word.state = .on
        bar.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: field))
        XCTAssertEqual(status.stringValue, UIStrings.text("Invalid expression"))
        bar.perform(.forward)
        XCTAssertEqual(queries.count, 1)
        word.state = .off
        bar.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: field))
        XCTAssertEqual(status.stringValue, "")
        bar.perform(.forward)
        XCTAssertEqual(queries.count, 2)
        field.stringValue = "needle"

        let suite = "Milix.Tests.SearchOptions." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = AppSettings(defaults: defaults)
        settings.searchDefaultMatchAsRegex = false
        settings.alwaysUseRegexInSearch = false
        settings.searchDefaultWrapAround = true
        let wrap = try XCTUnwrap(views.compactMap { $0 as? NSButton }.first { $0.title == UIStrings.text("Wrap") })
        bar.show(settings: settings)
        XCTAssertEqual(regex.state, .off)
        XCTAssertEqual(wrap.state, .on)
        regex.state = .on
        wrap.state = .off
        XCTAssertTrue(bar.control(field, textView: NSTextView(), doCommandBy: #selector(NSResponder.cancelOperation(_:))))
        bar.show(settings: settings)
        bar.perform(.forward)
        XCTAssertTrue(try XCTUnwrap(queries.last).matchMode.contains(.regularExpression))
        XCTAssertEqual(queries.last?.wrapAround, false)

        regex.state = .off
        settings.alwaysUseRegexInSearch = true
        bar.show(settings: settings)
        XCTAssertEqual(regex.state, .on)
        XCTAssertFalse(regex.isEnabled)
    }

    @MainActor
    func testFindForwardBackwardAndNoWrapInLiveTerminal() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TILIX_RUN_APPKIT_SMOKE"] == "1")
        let engine = SwiftTermEngine()
        let suite = "Milix.Tests.LiveSearch." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = AppSettings(defaults: defaults)
        let controller = TerminalViewController(engine: engine, profiles: ProfileStore(), settings: settings)
        let window = NSWindow(contentRect: .init(x: 0, y: 0, width: 720, height: 390),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.contentViewController = controller
        if let screen = try AppKitSmokeDisplay.selected() { window.keepOnScreen(screen) }
        window.orderFront(nil)
        try AppKitSmokeDisplay.assertPlacement(window)
        defer { engine.terminate(); window.orderOut(nil) }
        let program = #"""
        printf 'tilix-needle one\r\ntilix-needle two\r\n'
        while IFS= read -r label; do
          printf '\033]2;%s %s\a' "$label" "$(stty size)"
        done
        """#
        try engine.spawn(command: ["/bin/sh", "-c", program], workingDirectory: nil, environment: [:])
        let bar = try XCTUnwrap((controller.view as? TerminalChromeView)?.searchBar)
        XCTAssertTrue(bar.isHidden)
        controller.perform(.findNext)
        XCTAssertTrue(bar.isHidden)

        let deadline = Date().addingTimeInterval(4)
        while !(String(data: engine.scrollbackData(), encoding: .utf8)?.contains("tilix-needle two") ?? false), Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.03))
        }
        func readGrid(_ label: String) throws -> [Int] {
            window.contentView?.layoutSubtreeIfNeeded()
            engine.feed(label + "\n")
            let deadline = Date().addingTimeInterval(3)
            let prefix = label + " "
            while engine.windowTitle?.hasPrefix(prefix) != true, Date() < deadline {
                RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02))
            }
            let title = try XCTUnwrap(engine.windowTitle)
            XCTAssertTrue(title.hasPrefix(prefix))
            let grid = title.dropFirst(prefix.count).split(separator: " ").compactMap { Int($0) }
            XCTAssertEqual(grid.count, 2)
            return grid
        }
        let closed = try readGrid("closed")
        controller.perform(.find)
        XCTAssertEqual(try readGrid("open"), closed)
        XCTAssertFalse(bar.isHidden)
        XCTAssertFalse(bar.frame.isEmpty)
        XCTAssertTrue(bar.frame.intersects(engine.view.frame))
        bar.dismiss()
        XCTAssertEqual(try readGrid("closed-again"), closed)

        let query = TerminalSearchQuery(text: "tilix-needle", wrapAround: false)
        XCTAssertTrue(engine.findNext(query))
        XCTAssertTrue(engine.findNext(query))
        XCTAssertFalse(engine.findNext(query))
        XCTAssertTrue(engine.findPrevious(query))
        XCTAssertFalse(engine.findPrevious(query))
        XCTAssertEqual(engine.getSelectedText(), "tilix-needle")
        let view = try XCTUnwrap(engine.view as? SwiftTerm.TerminalView)
        let firstRow = view.selection.start.row
        XCTAssertFalse(engine.findPrevious(query))
        XCTAssertEqual(view.selection.start.row, firstRow)
        let wrapping = TerminalSearchQuery(text: "tilix-needle", wrapAround: true)
        XCTAssertTrue(engine.findPrevious(wrapping))
        XCTAssertEqual(view.selection.start.row, firstRow + 1)
        XCTAssertTrue(engine.findNext(wrapping))
        XCTAssertEqual(view.selection.start.row, firstRow)

        func searchField(in view: NSView) -> NSSearchField? {
            (view as? NSSearchField) ?? view.subviews.lazy.compactMap { searchField(in: $0) }.first
        }
        let field = try XCTUnwrap(searchField(in: bar))
        controller.perform(.find)
        field.stringValue = "tilix-needle"
        XCTAssertTrue(bar.control(field, textView: NSTextView(), doCommandBy: #selector(NSResponder.cancelOperation(_:))))
        XCTAssertTrue(bar.isHidden)
        XCTAssertTrue(window.firstResponder === view)
        XCTAssertEqual(engine.getSelectedText(), "tilix-needle")

        controller.perform(.findNext)
        XCTAssertEqual(view.selection.start.row, firstRow + 1)
        controller.perform(.findPrevious)
        XCTAssertEqual(view.selection.start.row, firstRow)
        XCTAssertTrue(bar.isHidden)
        XCTAssertTrue(window.firstResponder === view)

        let edges = TerminalSearchQuery(text: "tilix-needle (one|two)",
                                        matchMode: .regularExpression, wrapAround: false)
        engine.clearSearch()
        XCTAssertTrue(engine.findPrevious(edges))
        XCTAssertEqual(engine.getSelectedText(), "tilix-needle two")
        XCTAssertFalse(engine.findNext(edges))
        XCTAssertEqual(engine.getSelectedText(), "tilix-needle two")
        XCTAssertTrue(engine.findPrevious(edges))
        XCTAssertEqual(engine.getSelectedText(), "tilix-needle one")
        XCTAssertFalse(engine.findPrevious(edges))
        XCTAssertEqual(engine.getSelectedText(), "tilix-needle one")
        XCTAssertTrue(engine.findNext(edges))
        XCTAssertEqual(engine.getSelectedText(), "tilix-needle two")
    }
}

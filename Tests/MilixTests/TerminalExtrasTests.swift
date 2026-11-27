import AppKit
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

    func testTilixHyperlinkCSVAndCaptureSubstitutions() throws {
        let matcher = HyperlinkMatcher(entries: [#""build,([0-9]+)","open https://example.invalid/$1",true"#,
                                                  #"bad-regex[,ignored,false"#])
        let match = try XCTUnwrap(matcher.find(in: "see BUILD,42 now", utf16Offset: 9))
        XCTAssertEqual(match.groups, ["BUILD,42", "42"])
        XCTAssertEqual(match.substitute(in: "$0 $1 $10"), "BUILD,42 42 $10")
        XCTAssertNil(matcher.find(in: "see BUILD,42 now", utf16Offset: 0))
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
    func testFindForwardBackwardAndNoWrapInLiveTerminal() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TILIX_RUN_APPKIT_SMOKE"] == "1")
        let engine = SwiftTermEngine()
        let window = NSWindow(contentRect: .init(x: 0, y: 0, width: 720, height: 390),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = engine.view
        if let screen = try AppKitSmokeDisplay.selected() { window.keepOnScreen(screen) }
        window.orderFront(nil)
        try AppKitSmokeDisplay.assertPlacement(window)
        defer { engine.terminate(); window.orderOut(nil) }
        try engine.spawn(command: ["/bin/zsh", "-f", "-c", "printf 'tilix-needle one\\r\\ntilix-needle two\\r\\n'; read _"],
                         workingDirectory: nil, environment: [:])
        let deadline = Date().addingTimeInterval(4)
        while !(String(data: engine.scrollbackData(), encoding: .utf8)?.contains("tilix-needle two") ?? false), Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.03))
        }
        let query = TerminalSearchQuery(text: "tilix-needle", wrapAround: false)
        XCTAssertTrue(engine.findNext(query))
        XCTAssertTrue(engine.findNext(query))
        XCTAssertFalse(engine.findNext(query))
        XCTAssertTrue(engine.findPrevious(query))
        XCTAssertFalse(engine.findPrevious(query))
        XCTAssertEqual(engine.getSelectedText(), "tilix-needle")
    }
}

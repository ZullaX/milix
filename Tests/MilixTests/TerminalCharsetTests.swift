import AppKit
import XCTest
@testable import Milix
@testable import MilixCore

final class TerminalCharsetTests: XCTestCase {
    func testSplitMultibyteCharactersKeepTerminalControls() throws {
        let charset = try XCTUnwrap(TerminalCharset("SHIFT_JIS"))
        XCTAssertEqual(charset.decode([0x1B, 0x5B, 0x33, 0x31, 0x6D, 0x82][...]), Array("\u{1B}[31m".utf8))
        XCTAssertEqual(charset.decode([0xA0, 0x0D, 0x0A][...]), Array("あ\r\n".utf8))
        XCTAssertEqual(charset.encode(Array("あ🙂\r".utf8)[...]), [0x82, 0xA0, 0x3F, 0x0D])
        XCTAssertTrue(TerminalCharset.supported.contains("SHIFT_JIS"))
        XCTAssertEqual(charset.decode([0x5C, 0x7E][...]), [0x5C, 0x7E])
    }

    @MainActor
    func testLiveProfileEncodingConvertsPTYInputAndOutputAndCanSwitchFromMenu() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TILIX_RUN_APPKIT_SMOKE"] == "1")
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let previous = PathConfiguration.current
        PathConfiguration.current = PathConfiguration(applicationSupport: folder)
        defer { PathConfiguration.current = previous; try? FileManager.default.removeItem(at: folder) }
        let suite = "Milix.Tests.Charset." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = AppSettings(defaults: defaults)
        settings.encodings = ["UTF-8", "WINDOWS-1251"]
        let profiles = ProfileStore()
        var profile = profiles.profile(id: profiles.defaultProfileID)
        profile.encoding = "WINDOWS-1251"
        try profiles.update(profile, id: profile.id)

        let app = NSApplication.shared
        let engine = SwiftTermEngine()
        let terminal = TerminalViewController(engine: engine, profiles: profiles, settings: settings)
        let window = NSWindow(contentRect: .init(x: 0, y: 0, width: 720, height: 390),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.contentViewController = terminal
        if let screen = try AppKitSmokeDisplay.selected() { window.keepOnScreen(screen) }
        window.orderFrontRegardless()
        defer { terminal.terminate(); window.orderOut(nil) }
        try AppKitSmokeDisplay.assertPlacement(window)
        terminal.overrideCommand = #"/bin/zsh -f -c 'stty -echo; printf "\317\360\350\342\345\362\n"; IFS= read -r line; print -rn -- "$line" | /usr/bin/od -An -tx1; IFS= read -r line; print -rn -- "$line" | /usr/bin/od -An -tx1; read -r line'"#
        try terminal.start(workingDirectory: folder.path)
        let input = try XCTUnwrap(terminal.terminalView as? NSTextInputClient)
        let range = NSRange(location: NSNotFound, length: 0)
        func waitForOutput(_ text: String) -> Bool {
            let deadline = Date().addingTimeInterval(4)
            repeat {
                if String(decoding: engine.scrollbackData(), as: UTF8.self).contains(text) { return true }
                RunLoop.main.run(until: Date().addingTimeInterval(0.03))
            } while Date() < deadline
            return false
        }
        XCTAssertTrue(waitForOutput("Привет"))
        input.insertText("Я\r", replacementRange: range)
        XCTAssertTrue(waitForOutput("df"))

        let menu = terminal.makeActionsMenu()
        terminal.menuNeedsUpdate(menu)
        let encodings = try XCTUnwrap(menu.item(withTitle: UIStrings.text("Encoding"))?.submenu)
        XCTAssertEqual(encodings.item(withTitle: "WINDOWS-1251")?.state, .on)
        let utf8 = try XCTUnwrap(encodings.item(withTitle: "UTF-8"))
        XCTAssertTrue(app.sendAction(try XCTUnwrap(utf8.action), to: utf8.target, from: utf8))
        XCTAssertEqual(terminal.terminalEncoding, "UTF-8")
        input.insertText("Я\r", replacementRange: range)
        XCTAssertTrue(waitForOutput("d0  af"))
        XCTAssertTrue(terminal.isRunning)
    }
}

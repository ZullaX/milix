import AppKit
import class SwiftTerm.TerminalView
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

    func testTilixEncodingNamesResolveToSystemCodecsWithoutChangingControls() throws {
        let added = [
            "ISO-8859-8-I", "MAC_ARABIC", "MAC_CE", "MAC_DEVANAGARI", "MAC_FARSI",
            "MAC_GREEK", "MAC_GUJARATI", "MAC_GURMUKHI", "MAC_HEBREW", "MAC_ICELANDIC",
            "MAC_ROMAN", "MAC_ROMANIAN", "MAC_TURKISH"
        ]
        XCTAssertTrue(Set(added).isSubset(of: TerminalCharset.supported))
        let roman = try XCTUnwrap(TerminalCharset("MAC_ROMAN"))
        let controlsAndAccent: [UInt8] = [27, 91, 51, 49, 109, 0x8E, 13, 127]
        let text = Array("\u{1B}[31mé\r\u{7F}".utf8)
        XCTAssertEqual(roman.decode(controlsAndAccent[...]), text)
        XCTAssertEqual(roman.encode(text[...]), controlsAndAccent)
        let hebrew = try XCTUnwrap(TerminalCharset("ISO-8859-8-I"))
        XCTAssertEqual(hebrew.decode([0xE0][...]), Array("א".utf8))
        XCTAssertEqual(hebrew.encode(Array("א".utf8)[...]), [0xE0])
    }

    func testLegacyCodecsPreserveDeleteAndASCIICommandPunctuation() throws {
        for (name, glyph, byte) in [("MAC_CROATIAN", "č", UInt8(0xE8)), ("MAC_UKRAINIAN", "ї", UInt8(0xBB)),
                                    ("MAC-CYRILLIC", "ј", UInt8(0xC0))] {
            XCTAssertTrue(TerminalCharset.supported.contains(name))
            let charset = try XCTUnwrap(TerminalCharset(name))
            let text = Array("\(glyph)\u{7F}\(glyph)".utf8)
            XCTAssertEqual(charset.encode(text[...]), [byte, 127, byte])
            XCTAssertEqual(charset.decode([byte, 127, byte][...]), text)
        }

        XCTAssertTrue(TerminalCharset.supported.contains("ARMSCII-8"))
        let armenian = try XCTUnwrap(TerminalCharset("ARMSCII-8"))
        let text = Array("Հայ(a,b-c.d)\r".utf8)
        let wire: [UInt8] = [0xD0, 0xB3, 0xDB, 40, 97, 44, 98, 45, 99, 46, 100, 41, 13]
        XCTAssertEqual(armenian.encode(text[...]), wire)
        XCTAssertEqual(armenian.decode(wire[...]), text)
    }

    func testIBM864KeepsTerminalPercentCommandsAndDecodesArabicPercent() throws {
        XCTAssertTrue(TerminalCharset.supported.contains("IBM864"))
        let charset = try XCTUnwrap(TerminalCharset("IBM864"))
        XCTAssertTrue(charset.decode([27, 37][...]).isEmpty)
        let decoded = charset.decode([71, 37][...])
        XCTAssertEqual(decoded, Array("\u{1B}%G٪".utf8))
        XCTAssertEqual(charset.encode(Array("٪".utf8)[...]), [37])
    }

    func testVISCIIConvertsVietnameseLettersAndKeepsANSIAndKeyboardBytes() throws {
        XCTAssertTrue(TerminalCharset.supported.contains("VISCII"))
        let charset = try XCTUnwrap(TerminalCharset("VISCII"))
        let wire: [UInt8] = [27, 91, 51, 49, 109, 2, 5, 6, 20, 25, 30, 13, 10]
        let text = Array("\u{1B}[31mẲẴẪỶỸỴ\r\n".utf8)
        XCTAssertEqual(charset.decode(wire[...]), text)
        XCTAssertEqual(charset.encode(text[...]), wire)
        XCTAssertEqual(charset.encode([2, 5, 6, 20, 25, 30][...]), [2, 5, 6, 20, 25, 30])
    }

    func testTCVNPreservesPTYControlsAndDecodesSplitVietnameseText() throws {
        XCTAssertTrue(TerminalCharset.supported.contains("TCVN"))
        let charset = try XCTUnwrap(TerminalCharset("TCVN"))
        XCTAssertEqual(charset.decode([27, 91, 51, 49, 109, 65][...]), Array("\u{1B}[31mA".utf8))
        XCTAssertEqual(charset.decode([0xB0, 0x11, 13, 10][...]), Array("\u{300}Ứ\r\n".utf8))
        let wire: [UInt8] = [0x54, 0x69, 0xD5, 0x6E, 0x67, 0x20, 0x56, 0x69, 0xD6, 0x74]
        let text = Array("Tiếng Việt".utf8)
        XCTAssertEqual(charset.decode(wire[...]), text)
        XCTAssertEqual(charset.encode(text[...]), wire)
        XCTAssertEqual(charset.encode([17, 19, 27, 91, 109][...]), [17, 19, 27, 91, 109])
    }

    func testISO2022KoreanInputResetsShiftForASCIIAndTerminalControls() throws {
        let charset = try XCTUnwrap(TerminalCharset("ISO-2022-KR"))
        let text = "한A\u{1B}[31m국"
        let expected: [UInt8] = [27, 36, 41, 67, 14, 71, 81, 15, 65, 27, 91, 51, 49, 109, 14, 49, 57, 15]
        XCTAssertEqual(charset.encode(Array(text.utf8)[...]), expected)
        XCTAssertEqual(charset.decode(expected[...]), Array(text.utf8))
    }

    @MainActor
    func testISO2022KeepsColorSequencesSeparateFromShiftedTextAcrossReads() throws {
        _ = NSApplication.shared
        let fixtures: [(String, [UInt8], [UInt8], [UInt8], [UInt8], String)] = [
            ("ISO-2022-JP", [27, 36, 66], [70, 124], [75, 92], [27, 40, 66], "日本"),
            ("ISO-2022-KR", [27, 36, 41, 67, 14], [71, 81], [49, 57], [15], "한국")
        ]
        for (name, designation, first, second, reset, text) in fixtures {
            XCTAssertTrue(TerminalCharset.supported.contains(name), name)
            let charset = try XCTUnwrap(TerminalCharset(name))
            let scalars = Array(text)
            let chunks: [[UInt8]] = [
                Array(designation.dropLast()), Array(designation.suffix(1)) + Array(first.prefix(1)),
                Array(first.suffix(1)) + [27, 91], [51, 49, 109] + second, reset + [13, 10]
            ]
            let decoded = chunks.flatMap { charset.decode($0[...]) }
            XCTAssertEqual(String(decoding: decoded, as: UTF8.self), "\(scalars[0])\u{1B}[31m\(scalars[1])\r\n", name)

            let input = charset.encode(Array(text.utf8)[...])
            XCTAssertEqual(input, designation + first + second + reset, name)
            XCTAssertEqual(charset.encode([13, 27, 91, 65][...]), [13, 27, 91, 65], name)
            XCTAssertEqual(charset.decode(input[...]), Array(text.utf8), name)

            let engine = SwiftTermEngine()
            defer { engine.terminate() }
            engine.setEncoding(name)
            let terminal = try XCTUnwrap(engine.view as? TerminalView).getTerminal()
            let wire = designation + first + [27, 91, 51, 49, 109] + second + reset
            let octal = wire.map { String(format: "\\%03o", $0) }.joined()
            try engine.spawn(command: ["/bin/sh", "-c", "printf '\(octal)'"], workingDirectory: nil, environment: [:])
            let deadline = Date().addingTimeInterval(2)
            while terminal.getCharData(col: 2, row: 0)?.attribute.fg != .ansi256(code: 1), Date() < deadline {
                RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02))
            }
            XCTAssertEqual(terminal.getCharData(col: 2, row: 0)?.attribute.fg, .ansi256(code: 1), name)
            let firstCell = try XCTUnwrap(terminal.getCharData(col: 0, row: 0))
            let secondCell = try XCTUnwrap(terminal.getCharData(col: 2, row: 0))
            XCTAssertEqual(terminal.getCharacter(for: firstCell), scalars[0], name)
            XCTAssertEqual(terminal.getCharacter(for: secondCell), scalars[1], name)
        }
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
        let assistants = try XCTUnwrap(menu.item(withTitle: UIStrings.text("Assistants"))?.submenu)
        XCTAssertNotNil(assistants.item(withTitle: UIStrings.text("Bookmarks…")))
        XCTAssertNotNil(menu.item(withTitle: UIStrings.text("Read Only")))
        let other = try XCTUnwrap(menu.item(withTitle: UIStrings.text("Other"))?.submenu)
        let encodings = try XCTUnwrap(other.item(withTitle: UIStrings.text("Encoding"))?.submenu)
        XCTAssertEqual(encodings.item(withTitle: "WINDOWS-1251")?.state, .on)
        let utf8 = try XCTUnwrap(encodings.item(withTitle: "UTF-8"))
        XCTAssertTrue(app.sendAction(try XCTUnwrap(utf8.action), to: utf8.target, from: utf8))
        XCTAssertEqual(terminal.terminalEncoding, "UTF-8")
        input.insertText("Я\r", replacementRange: range)
        XCTAssertTrue(waitForOutput("d0  af"))
        XCTAssertTrue(terminal.isRunning)
    }

    @MainActor
    func testNamedTerminalActionsAndMenusTargetTheSelectedProfileAndEncoding() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TILIX_RUN_APPKIT_SMOKE"] == "1")
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let previous = PathConfiguration.current
        PathConfiguration.current = PathConfiguration(applicationSupport: folder)
        defer { PathConfiguration.current = previous; try? FileManager.default.removeItem(at: folder) }
        let suite = "Milix.Tests.NamedTerminalActions." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = AppSettings(defaults: defaults)
        let profiles = ProfileStore()
        let chosen = profiles.createProfile(name: "Action target")
        let app = NSApplication.shared
        let controller = AppWindowController(profiles: profiles, settings: settings,
                                             preferredScreen: try AppKitSmokeDisplay.selected())
        controller.launch()
        defer { controller.window?.close() }
        let background = try XCTUnwrap(controller.activeSession)
        let target = try XCTUnwrap(background.activeTerminal)
        let foreground = controller.createSession(profileID: profiles.defaultProfileID, workingDirectory: nil)
        let router = ActionRouter(window: controller)
        XCTAssertTrue(router.execute(actionId: "terminal.profile-select", session: background,
                                     terminalUUID: target.uuid, parameter: chosen.id))
        XCTAssertEqual(target.profileID, chosen.id)
        XCTAssertEqual(foreground.activeTerminal?.profileID, profiles.defaultProfileID)
        XCTAssertTrue(router.execute(actionId: "terminal.encoding-select", session: background,
                                     terminalUUID: target.uuid, parameter: "windows-1251"))
        XCTAssertEqual(target.terminalEncoding, "WINDOWS-1251")
        XCTAssertFalse(router.execute(actionId: "terminal.encoding-select", session: background, parameter: "invalid"))
        XCTAssertFalse(router.execute(actionId: "terminal.profile-select", session: background, parameter: "invalid"))
        XCTAssertFalse(router.execute(actionId: "terminal.profile-select", session: background,
                                      terminalUUID: UUID().uuidString, parameter: chosen.id))

        controller.activateSession(uuid: background.uuid)
        let menu = target.makeContextMenu(link: nil)
        let profileMenu = try XCTUnwrap(menu.item(withTitle: UIStrings.text("Profile"))?.submenu)
        let encodingMenu = try XCTUnwrap(menu.item(withTitle: UIStrings.text("Encoding"))?.submenu)
        XCTAssertEqual(profileMenu.item(withTitle: chosen.name)?.state, .on)
        XCTAssertEqual(encodingMenu.item(withTitle: "WINDOWS-1251")?.state, .on)
        let oldWindows = Set(app.windows.map(ObjectIdentifier.init))
        defer {
            for window in app.windows where !oldWindows.contains(ObjectIdentifier(window)) { window.close() }
        }
        let editProfile = try XCTUnwrap(profileMenu.item(withTitle: UIStrings.text("Edit Profile")))
        XCTAssertTrue(app.sendAction(try XCTUnwrap(editProfile.action), to: editProfile.target, from: editProfile))
        let preferences = try XCTUnwrap(app.windows.first { !oldWindows.contains(ObjectIdentifier($0)) && $0.isVisible })
        XCTAssertEqual(preferences.title, UIStrings.text("Milix Preferences"))
        let editEncoding = try XCTUnwrap(encodingMenu.item(withTitle: UIStrings.text("Edit Encodings")))
        XCTAssertTrue(app.sendAction(try XCTUnwrap(editEncoding.action), to: editEncoding.target, from: editEncoding))
        XCTAssertTrue(router.execute(actionId: "terminal.encoding-preference", session: background))
        XCTAssertTrue(preferences.isVisible)
    }

}

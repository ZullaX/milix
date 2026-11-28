import AppKit
import struct SwiftTerm.Position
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
        var pendingOutput = false
        engine.onPendingOutputChange = { pendingOutput = $0 }
        let columns = engine.columns
        let scroller = try XCTUnwrap(engine.view.subviews.compactMap { $0 as? NSScroller }.first)
        let otherScroller = try XCTUnwrap(other.view.subviews.compactMap { $0 as? NSScroller }.first)
        XCTAssertEqual(scroller.alphaValue, 0)
        XCTAssertEqual(otherScroller.alphaValue, 0)
        defer { engine.terminate() }
        try engine.spawn(command: ["/bin/sh", "-c",
                                   #"i=0; while [ "$i" -lt 100 ]; do echo line; i=$((i + 1)); done; echo history-ready; read value; while [ "$i" -lt 300 ]; do echo line; i=$((i + 1)); done"#],
                         workingDirectory: nil, environment: [:])
        XCTAssertTrue(waitFor { scroller.isEnabled && scroller.alphaValue == 1 })
        XCTAssertEqual(engine.columns, columns)
        XCTAssertEqual(scroller.scrollerStyle, .legacy)
        XCTAssertGreaterThan(scroller.knobProportion, 0)
        let initialSize = scroller.knobProportion
        XCTAssertLessThan(initialSize, 1)
        XCTAssertTrue(waitFor { String(decoding: engine.scrollbackData(), as: UTF8.self).contains("history-ready") })
        engine.scroll(lines: -25)
        XCTAssertFalse(pendingOutput)
        engine.feedWireBytes(Data("\n".utf8))
        XCTAssertTrue(waitFor { !engine.isRunning && scroller.knobProportion < initialSize })
        XCTAssertTrue(pendingOutput)
        XCTAssertLessThan(scroller.doubleValue, 1)
        engine.scrollToBottom()
        XCTAssertFalse(pendingOutput)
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
    func testLiveBellIndicatorExpiresAfterMostRecentBell() throws {
        _ = NSApplication.shared
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let previous = PathConfiguration.current
        PathConfiguration.current = PathConfiguration(applicationSupport: folder)
        defer {
            PathConfiguration.current = previous
            try? FileManager.default.removeItem(at: folder)
        }
        let profiles = ProfileStore()
        var profile = profiles.createProfile(name: "Bell icon")
        profile.terminalBell = .icon
        try profiles.update(profile, id: profile.id)
        let panel = TerminalViewController(state: TerminalState(profileID: profile.id, directory: folder.path),
                                           profiles: profiles, settings: AppSettings())
        let chrome = try XCTUnwrap(panel.view as? TerminalChromeView)
        let input = try XCTUnwrap(panel.terminalView as? NSTextInputClient)
        panel.overrideCommand = "/bin/sh -c " + Bookmark.quote(#"printf '\a'; read -r _; printf '\a'; read -r _"#)
        try panel.start()
        defer { panel.terminate() }

        XCTAssertTrue(waitFor { !chrome.bellIndicator.isHidden })
        let firstBell = Date()
        RunLoop.main.run(until: firstBell.addingTimeInterval(1.5))
        input.insertText("\r", replacementRange: NSRange(location: NSNotFound, length: 0))
        RunLoop.main.run(until: firstBell.addingTimeInterval(5.2))
        XCTAssertFalse(chrome.bellIndicator.isHidden)
        XCTAssertTrue(waitFor { chrome.bellIndicator.isHidden })
        XCTAssertTrue(panel.isRunning)
    }

    @MainActor
    func testImplicitLinkKeepsMixedIPv6LiteralAndPort() throws {
        _ = NSApplication.shared
        let engine = SwiftTermEngine()
        let view = try XCTUnwrap(engine.view as? TerminalView)
        let url = "https://[::ffff:192.0.2.1]:8443/path"
        view.feed(text: "See " + url + ".")
        let terminal = view.getTerminal()
        for column in [4, 16, 32] {
            XCTAssertEqual(terminal.link(at: .screen(Position(col: column, row: 0)), mode: .explicitAndImplicit), url)
        }
    }

    @MainActor
    func testImplicitWebLinksExcludeTrailingSentencePunctuation() throws {
        _ = NSApplication.shared
        let engine = SwiftTermEngine()
        let view = try XCTUnwrap(engine.view as? TerminalView)
        let urls = ["HTTPS://example.net/path?a=x!y", "http://example.net/path", "ftp://example.net/item"]
        view.feed(text: zip(urls, ["?!", "!", "?"]).map { $0 + $1 }.joined(separator: "\r\n"))
        let terminal = view.getTerminal()
        for (row, url) in urls.enumerated() {
            XCTAssertEqual(terminal.link(at: .screen(Position(col: 0, row: row)), mode: .explicitAndImplicit), url)
            XCTAssertNil(terminal.link(at: .screen(Position(col: url.count, row: row)), mode: .explicitAndImplicit))
        }
    }

    @MainActor
    func testTilixNetworkSchemesRemainClickableAcrossSoftWrap() throws {
        _ = NSApplication.shared
        for url in ["telnet://host.example:2323", "ftps://host.example/archive",
                    "sftp://host.example/archive", "webcal://host.example/calendar", "nntp://host.example/topic"] {
            let engine = SwiftTermEngine()
            engine.setSize(columns: 20, rows: 8)
            let view = try XCTUnwrap(engine.view as? TerminalView)
            view.feed(text: url + "!\r\n")
            let terminal = view.getTerminal()
            for point in [Position(col: 0, row: 0), Position(col: 2, row: 1)] {
                XCTAssertEqual(terminal.link(at: .screen(point), mode: .explicitAndImplicit), url)
            }
        }
    }

    @MainActor
    func testImplicitFileLinksRequireAnAbsoluteURIPath() throws {
        _ = NSApplication.shared
        let engine = SwiftTermEngine()
        let view = try XCTUnwrap(engine.view as? TerminalView)
        let lines = ["file:/tmp/test.", "FILE:///tmp/test!", "file://localhost/tmp/test",
                     "file:/", "file:relative/path", "file:////tmp/test", "file://localhost"]
        view.feed(text: lines.joined(separator: "\r\n"))
        let terminal = view.getTerminal()
        let actual = lines.indices.map { terminal.link(at: .screen(Position(col: 0, row: $0)), mode: .explicitAndImplicit) }
        XCTAssertEqual(actual, ["file:/tmp/test", "FILE:///tmp/test", "file://localhost/tmp/test",
                                "file:/", nil, nil, nil])
    }

    @MainActor
    func testSearchUsesWordBoundariesAndRegexContextOnTheSameLine() throws {
        _ = NSApplication.shared
        let engine = SwiftTermEngine()
        let view = try XCTUnwrap(engine.view as? TerminalView)
        view.feed(text: "foobar foo foo_bar foo\r\n")
        let word = TerminalSearchQuery(text: "foo", matchMode: .wholeWord, wrapAround: false)
        XCTAssertTrue(engine.findNext(word))
        XCTAssertEqual(view.selection.start, Position(col: 7, row: 0))
        XCTAssertTrue(engine.findNext(word))
        XCTAssertEqual(view.selection.start, Position(col: 19, row: 0))
        XCTAssertFalse(engine.findNext(word))
        XCTAssertTrue(engine.findPrevious(word))
        XCTAssertEqual(view.selection.start, Position(col: 7, row: 0))
        XCTAssertFalse(engine.findPrevious(word))

        let anchored = TerminalSearchQuery(text: "foo(?=bar)|^bar", matchMode: .regularExpression, wrapAround: false)
        XCTAssertTrue(engine.findNext(anchored))
        XCTAssertEqual(view.selection.start, Position(col: 0, row: 0))
        XCTAssertFalse(engine.findNext(anchored))

        let context = TerminalSearchQuery(text: "foo(?=bar)|(?<=foo)bar", matchMode: .regularExpression, wrapAround: false)
        XCTAssertTrue(engine.findNext(context))
        XCTAssertEqual(view.selection.start, Position(col: 0, row: 0))
        XCTAssertTrue(engine.findNext(context))
        XCTAssertEqual(view.selection.start, Position(col: 3, row: 0))
        XCTAssertTrue(engine.findPrevious(context))
        XCTAssertEqual(view.selection.start, Position(col: 0, row: 0))

        view.feed(text: "🙂foobar\r\n")
        let resetStart = TerminalSearchQuery(text: #"(?<=🙂)foo\Kbar"#, matchMode: .regularExpression, wrapAround: false)
        XCTAssertTrue(engine.findNext(resetStart))
        XCTAssertEqual(view.selection.start, Position(col: 5, row: 1))
        XCTAssertEqual(engine.getSelectedText(), "bar")
        engine.clearSearch()
        XCTAssertTrue(engine.findPrevious(resetStart))
        XCTAssertEqual(engine.getSelectedText(), "bar")
    }

    @MainActor
    func testWholeWordRegexAlternationUsesTilixBoundaryPlacement() throws {
        _ = NSApplication.shared
        let engine = SwiftTermEngine()
        let view = try XCTUnwrap(engine.view as? TerminalView)
        view.feed(text: "xfoo foox xbar barx\r\n")
        let query = TerminalSearchQuery(text: "foo|bar", matchMode: [.regularExpression, .wholeWord], wrapAround: false)

        XCTAssertTrue(engine.findNext(query))
        XCTAssertEqual(view.selection.start, Position(col: 5, row: 0))
        XCTAssertEqual(engine.getSelectedText(), "foo")
        XCTAssertTrue(engine.findNext(query))
        XCTAssertEqual(view.selection.start, Position(col: 11, row: 0))
        XCTAssertEqual(engine.getSelectedText(), "bar")
        XCTAssertFalse(engine.findNext(query))
    }

    @MainActor
    func testLiteralSearchPreservesUnicodeFormAndEscapesRegexMetacharacters() throws {
        _ = NSApplication.shared
        let engine = SwiftTermEngine()
        let view = try XCTUnwrap(engine.view as? TerminalView)
        view.feed(text: "é. ÉX\r\ne\u{301}.\r\n")
        let query = TerminalSearchQuery(text: "É.", wrapAround: false)

        XCTAssertTrue(engine.findPrevious(query))
        XCTAssertEqual(view.selection.start, Position(col: 0, row: 0))
        XCTAssertEqual(Array(try XCTUnwrap(engine.getSelectedText()).utf8), [0xC3, 0xA9, 0x2E])
        XCTAssertFalse(engine.findPrevious(query))

        engine.clearSearch()
        XCTAssertTrue(engine.findNext(query))
        XCTAssertFalse(engine.findNext(query))
    }

    @MainActor
    func testSearchSelectsTheWholeCellForPartOfACombiningCharacter() throws {
        _ = NSApplication.shared
        let engine = SwiftTermEngine()
        let view = try XCTUnwrap(engine.view as? TerminalView)
        view.feed(text: "é.\r\ne\u{301}.\r\n")
        let base = TerminalSearchQuery(text: "e", wrapAround: false)
        XCTAssertTrue(engine.findPrevious(base))
        XCTAssertEqual(view.selection.start, Position(col: 0, row: 1))
        XCTAssertEqual(view.selection.end, Position(col: 1, row: 1))
        XCTAssertEqual(Array(try XCTUnwrap(engine.getSelectedText()).utf8), [0x65, 0xCC, 0x81])
        XCTAssertFalse(engine.findPrevious(base))

        let accent = TerminalSearchQuery(text: #"\x{301}"#, matchMode: .regularExpression, wrapAround: false)
        XCTAssertTrue(engine.findNext(accent))
        XCTAssertEqual(view.selection.start, Position(col: 0, row: 1))
        XCTAssertEqual(view.selection.end, Position(col: 1, row: 1))
        XCTAssertFalse(engine.findNext(accent))
    }

    @MainActor
    func testRegexSearchJoinsSoftWrappedRowsButKeepsExplicitLineBreaks() throws {
        _ = NSApplication.shared
        let engine = SwiftTermEngine()
        engine.setSize(columns: 20, rows: 12)
        let view = try XCTUnwrap(engine.view as? TerminalView)
        XCTAssertEqual(engine.columns, 20)
        view.feed(text: String(repeating: " ", count: 18) + "fooBAR\r\nfoo\r\nBAR\r\n")
        let query = TerminalSearchQuery(text: "foo(?=BAR)BAR", matchMode: .regularExpression, wrapAround: false)

        XCTAssertTrue(engine.findNext(query))
        XCTAssertEqual(view.selection.start, Position(col: 18, row: 0))
        XCTAssertEqual(view.selection.end, Position(col: 4, row: 1))
        XCTAssertEqual(engine.getSelectedText(), "fooBAR")
        XCTAssertFalse(engine.findNext(query))

        engine.clearSearch()
        XCTAssertTrue(engine.findPrevious(query))
        XCTAssertEqual(engine.getSelectedText(), "fooBAR")
        XCTAssertFalse(engine.findPrevious(query))
    }

    @MainActor
    func testSearchMapsWideGlyphAfterSoftWrapToItsTerminalCells() throws {
        _ = NSApplication.shared
        let engine = SwiftTermEngine()
        engine.setSize(columns: 20, rows: 12)
        let view = try XCTUnwrap(engine.view as? TerminalView)
        view.feed(text: String(repeating: " ", count: 18) + "x界tail\r\n")
        let query = TerminalSearchQuery(text: "界tail", wrapAround: false)

        for direction in [SearchDirection.forward, .backward] {
            engine.clearSearch()
            let found = direction == .forward ? engine.findNext(query) : engine.findPrevious(query)
            XCTAssertTrue(found)
            XCTAssertEqual(view.selection.start, Position(col: 0, row: 1))
            XCTAssertEqual(view.selection.end, Position(col: 6, row: 1))
            XCTAssertEqual(engine.getSelectedText(), "界tail")
        }
    }

    @MainActor
    func testFirstSearchStartsInVisibleScrollback() throws {
        _ = NSApplication.shared
        let engine = SwiftTermEngine()
        engine.setSize(columns: 30, rows: 12)
        let view = try XCTUnwrap(engine.view as? TerminalView)
        view.feed(text: "EARLYkey\r\n" + (1...80).map { "\($0)\r\n" }.joined() + "LATERkey\r\n")
        let query = TerminalSearchQuery(text: "[A-Z]+key", matchMode: .regularExpression, wrapAround: false)

        XCTAssertGreaterThan(view.getTerminal().getTopVisibleRow(), 0)
        XCTAssertTrue(engine.findNext(query))
        XCTAssertEqual(engine.getSelectedText(), "LATERkey")
        engine.clearSearch()
        view.scrollTo(row: 0)
        XCTAssertEqual(view.getTerminal().getTopVisibleRow(), 0)
        XCTAssertTrue(engine.findPrevious(query))
        XCTAssertEqual(engine.getSelectedText(), "EARLYkey")
    }

    @MainActor
    func testFirstForwardSearchIncludesLogicalLineCrossingViewportTop() throws {
        _ = NSApplication.shared
        let engine = SwiftTermEngine()
        engine.setSize(columns: 30, rows: 12)
        let view = try XCTUnwrap(engine.view as? TerminalView)
        view.feed(text: String(repeating: " ", count: 28) + "fooBAR" + String(repeating: " ", count: 356))
        XCTAssertEqual(view.getTerminal().getTopVisibleRow(), 1)

        let query = TerminalSearchQuery(text: "fooBAR", matchMode: .regularExpression, wrapAround: false)
        XCTAssertTrue(engine.findNext(query))
        XCTAssertEqual(engine.getSelectedText(), "fooBAR")
        XCTAssertFalse(engine.findNext(query))
    }

    @MainActor
    func testFirstBackwardSearchIncludesLogicalLineCrossingViewportBottom() throws {
        _ = NSApplication.shared
        let engine = SwiftTermEngine()
        engine.setSize(columns: 30, rows: 12)
        let view = try XCTUnwrap(engine.view as? TerminalView)
        view.feed(text: String(repeating: "filler\r\n", count: 11)
                  + String(repeating: " ", count: 28) + "fooBAR\r\n"
                  + String(repeating: "filler\r\n", count: 18))
        view.scrollTo(row: 0)
        XCTAssertEqual(view.getTerminal().getTopVisibleRow(), 0)

        let query = TerminalSearchQuery(text: "fooBAR", matchMode: .regularExpression, wrapAround: false)
        XCTAssertTrue(engine.findPrevious(query))
        XCTAssertEqual(engine.getSelectedText(), "fooBAR")
        XCTAssertFalse(engine.findPrevious(query))
    }

    @MainActor
    func testBackwardWrapFindsLastMatchOnTheSameSoftWrappedLine() throws {
        _ = NSApplication.shared
        let engine = SwiftTermEngine()
        engine.setSize(columns: 20, rows: 12)
        let view = try XCTUnwrap(engine.view as? TerminalView)
        view.feed(text: String(repeating: "x", count: 20) + "needle1"
                  + String(repeating: "x", count: 13) + "needle2\r\n")
        let query = TerminalSearchQuery(text: "needle[12]", matchMode: .regularExpression, wrapAround: true)

        XCTAssertTrue(engine.findPrevious(query))
        XCTAssertEqual(engine.getSelectedText(), "needle2")
        XCTAssertTrue(engine.findPrevious(query))
        XCTAssertEqual(engine.getSelectedText(), "needle1")
        XCTAssertTrue(engine.findPrevious(query))
        XCTAssertEqual(engine.getSelectedText(), "needle2")
    }

    @MainActor
    func testSearchIncludesWrappedRowsAtTrimmedScrollbackStart() throws {
        _ = NSApplication.shared
        let engine = SwiftTermEngine()
        engine.setSize(columns: 20, rows: 6)
        engine.setScrollbackLines(10)
        let view = try XCTUnwrap(engine.view as? TerminalView)
        view.feed(text: String(repeating: "x", count: 800) + "kept-needle\r\n")
        XCTAssertTrue(view.getTerminal().buffer.totalLinesTrimmed > 0)
        XCTAssertEqual(view.getTerminal().bufferLine(atRow: 0)?.isWrapped, true)
        let query = TerminalSearchQuery(text: "kept-needle", wrapAround: false)

        view.scrollTo(row: 0)
        XCTAssertTrue(engine.findNext(query))
        XCTAssertEqual(engine.getSelectedText(), "kept-needle")
        engine.clearSearch()
        engine.scrollToBottom()
        XCTAssertTrue(engine.findPrevious(query))
        XCTAssertEqual(engine.getSelectedText(), "kept-needle")
    }

    @MainActor
    func testSearchFollowsActiveBufferAndInPlaceOutput() throws {
        _ = NSApplication.shared
        let engine = SwiftTermEngine()
        let view = try XCTUnwrap(engine.view as? TerminalView)
        let query = TerminalSearchQuery(text: "[A-Z]+key", matchMode: .regularExpression, wrapAround: false)

        view.feed(text: "NORMALkey\r\n\u{1B}[?1049hALTBUFkey\r\n")
        XCTAssertTrue(engine.findPrevious(query))
        XCTAssertEqual(engine.getSelectedText(), "ALTBUFkey")

        view.feed(text: "\u{1B}[?1049l")
        XCTAssertTrue(engine.findPrevious(query))
        XCTAssertEqual(engine.getSelectedText(), "NORMALkey")

        view.feed(text: "\u{1B}[H\u{1B}[2KUPDATEDkey")
        XCTAssertTrue(engine.findPrevious(query))
        XCTAssertEqual(engine.getSelectedText(), "UPDATEDkey")
    }

    @MainActor
    func testLiveOSC6KeepsFileMetadataSeparateFromWorkingDirectory() throws {
        _ = NSApplication.shared
        let engine = SwiftTermEngine()
        defer { engine.terminate() }
        let terminal = try XCTUnwrap(engine.view as? TerminalView).getTerminal()
        let directory = FileManager.default.temporaryDirectory
        let directoryURI = directory.absoluteString
        let fileURI = directory.appendingPathComponent("current file.txt").absoluteString
        let program = #"""
        printf '\033]7;%s\a\033]6;%s\033\\' "$1" "$2"
        read -r _
        printf '\033]6;\a'
        read -r _
        printf '\033]6;%s\a' "$2"
        read -r _
        printf '\033c'
        read -r _
        printf '\033]6;%s\a' "$2"
        read -r _
        """#
        try engine.spawn(command: ["/bin/sh", "-c", program, "milix-osc6", directoryURI, fileURI],
                         workingDirectory: directory.path, environment: [:])
        XCTAssertTrue(waitFor { terminal.hostCurrentDocument == fileURI })
        XCTAssertEqual(terminal.hostCurrentDirectory, directoryURI)
        let workingDirectory = engine.localWorkingDirectory
        XCTAssertNotNil(workingDirectory)

        engine.feedWireBytes(Data("\n".utf8))
        XCTAssertTrue(waitFor { terminal.hostCurrentDocument == "" })
        XCTAssertEqual(terminal.hostCurrentDirectory, directoryURI)
        XCTAssertEqual(engine.localWorkingDirectory, workingDirectory)

        engine.feedWireBytes(Data("\n".utf8))
        XCTAssertTrue(waitFor { terminal.hostCurrentDocument == fileURI })
        engine.feedWireBytes(Data("\n".utf8))
        XCTAssertTrue(waitFor { terminal.hostCurrentDocument == nil })
        XCTAssertNil(terminal.hostCurrentDirectory)

        engine.feedWireBytes(Data("\n".utf8))
        XCTAssertTrue(waitFor { terminal.hostCurrentDocument == fileURI })
        engine.feedWireBytes(Data("\n".utf8))
        XCTAssertTrue(waitFor { !engine.isRunning })
        try engine.spawn(command: ["/bin/sh", "-c", "read -r _"], workingDirectory: directory.path, environment: [:])
        XCTAssertNil(terminal.hostCurrentDocument)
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
    func testProfileInitialGridAndCLIGeometryReachPTYBeforeCommandStarts() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TILIX_RUN_APPKIT_SMOKE"] == "1")
        _ = NSApplication.shared
        let paths = PathConfiguration.current
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        PathConfiguration.current = PathConfiguration(applicationSupport: folder)
        let suite = "Milix.Tests.InitialGrid." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer {
            defaults.removePersistentDomain(forName: suite)
            PathConfiguration.current = paths
            try? FileManager.default.removeItem(at: folder)
        }
        let profiles = ProfileStore()
        var profile = profiles.createProfile(name: "Small grid")
        profile.defaultSizeColumns = 57
        profile.defaultSizeRows = 19
        profile.cellHeightScale = 1.2
        try profiles.update(profile, id: profile.id)
        let settings = AppSettings(defaults: defaults)
        settings.useTabs = true
        let screen = try AppKitSmokeDisplay.selected()

        for (columns, rows, userOptions) in [(57, 19, []), (71, 23, ["--geometry", "71x23"])] {
            let marker = folder.appendingPathComponent("size-\(columns)")
            let command = "/bin/sh -c " + Bookmark.quote("stty size > " + Bookmark.quote(marker.path) + "; exec /bin/sh")
            let arguments = ["--profile", profile.id, "--command", command] + userOptions
            let host = try MilixApp(profiles: profiles, settings: settings,
                                    startup: CommandLineParams(arguments: arguments), preferredScreen: screen)
            host.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
            let controller = try XCTUnwrap(host.appWindow)
            defer {
                host.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification))
                controller.window?.close()
            }
            let panel = try XCTUnwrap(controller.activeSession?.activeTerminal)
            XCTAssertTrue(waitFor { (try? Data(contentsOf: marker).isEmpty) == false })
            let stty = try String(contentsOf: marker, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
            XCTAssertEqual(stty, "\(rows) \(columns)")
            XCTAssertEqual(panel.columns, columns)
            XCTAssertEqual(panel.rows, rows)

            let frame = controller.window?.frame
            let next = controller.createSession(profileID: profiles.defaultProfileID, workingDirectory: nil)
            XCTAssertEqual(controller.window?.frame, frame)
            XCTAssertEqual(next.activeTerminal?.columns, columns)
        }
    }

    @MainActor
    func testFixedGridScalesOnlyTheSelectedPaneWithoutResizingItsPTY() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TILIX_RUN_APPKIT_SMOKE"] == "1")
        _ = NSApplication.shared
        let previous = PathConfiguration.current
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        PathConfiguration.current = PathConfiguration(applicationSupport: folder)
        let suite = "Milix.Tests.FixedGrid." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer {
            defaults.removePersistentDomain(forName: suite)
            PathConfiguration.current = previous
            try? FileManager.default.removeItem(at: folder)
        }
        let settings = AppSettings(defaults: defaults)
        let profiles = ProfileStore()
        let session = SessionController(profileID: profiles.defaultProfileID, workingDirectory: folder.path,
                                        factory: DefaultTerminalFactory(profiles: profiles, settings: settings),
                                        settings: settings)
        let fixed = try XCTUnwrap(session.activeTerminal)
        session.addTerminal(relativeTo: fixed.uuid, orientation: .horizontal, side: .after,
                            state: TerminalState(profileID: profiles.defaultProfileID, directory: folder.path))
        let flexible = try XCTUnwrap(session.activeTerminal)
        let program = #"""
        while IFS= read -r label; do printf '\033]2;%s %s\a' "$label" "$(stty size)"; done
        """#
        for pane in [fixed, flexible] { pane.overrideCommand = "/bin/sh -c " + Bookmark.quote(program) }

        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 820, height: 460),
                              styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        window.contentViewController = session
        window.setContentSize(NSSize(width: 820, height: 460))
        if let screen = try AppKitSmokeDisplay.selected() { window.keepOnScreen(screen) }
        window.orderFrontRegardless()
        defer { session.terminate(); window.orderOut(nil) }
        try AppKitSmokeDisplay.assertPlacement(window)
        session.start()

        func grid(_ pane: TerminalViewController, label: String) throws -> [Int] {
            let input = try XCTUnwrap(pane.terminalView as? NSTextInputClient)
            input.insertText(label + "\r", replacementRange: NSRange(location: NSNotFound, length: 0))
            let prefix = label + " "
            XCTAssertTrue(waitFor { pane.titleVariables["title"]?.hasPrefix(prefix) == true })
            let title = try XCTUnwrap(pane.titleVariables["title"])
            return title.dropFirst(prefix.count).split(separator: " ").compactMap { Int($0) }
        }

        let chrome = try XCTUnwrap(fixed.view as? TerminalChromeView)
        let flexibleChrome = try XCTUnwrap(flexible.view as? TerminalChromeView)
        let initialGrid = try grid(fixed, label: "fixed-start")
        let flexibleGrid = try grid(flexible, label: "flexible-start")
        XCTAssertEqual(initialGrid.count, 2)
        XCTAssertEqual(flexibleGrid.count, 2)
        let terminal = fixed.terminalView
        let logicalSize = terminal.bounds.size
        let initialPresentation = terminal.convert(terminal.bounds, to: nil).size
        chrome.fixSizeButton.performClick(nil)
        XCTAssertEqual(chrome.fixSizeButton.state, .on)
        XCTAssertEqual(flexibleChrome.fixSizeButton.state, .off)

        window.setContentSize(NSSize(width: 1000, height: 550))
        window.contentView?.layoutSubtreeIfNeeded()
        XCTAssertEqual(try grid(fixed, label: "fixed-large"), initialGrid)
        XCTAssertNotEqual(try grid(flexible, label: "flexible-large"), flexibleGrid)
        XCTAssertEqual(terminal.bounds.size, logicalSize)
        let grown = terminal.convert(terminal.bounds, to: nil).size
        XCTAssertGreaterThan(grown.width, initialPresentation.width)
        XCTAssertEqual(grown.width / grown.height, logicalSize.width / logicalSize.height, accuracy: 0.01)

        window.setContentSize(NSSize(width: 600, height: 330))
        window.contentView?.layoutSubtreeIfNeeded()
        XCTAssertEqual(try grid(fixed, label: "fixed-small"), initialGrid)
        let shrunk = terminal.convert(terminal.bounds, to: nil).size
        XCTAssertLessThan(shrunk.width, initialPresentation.width)
        XCTAssertEqual(shrunk.width / shrunk.height, logicalSize.width / logicalSize.height, accuracy: 0.01)

        settings.terminalTitleStyle = .none
        XCTAssertFalse(fixed.showsTerminalHeader)
        let menu = fixed.makeContextMenu(link: nil)
        let unlock = try XCTUnwrap(menu.items.first { $0.tag == TerminalAction.fixSize.rawValue })
        XCTAssertEqual(unlock.state, .on)
        XCTAssertTrue(NSApp.sendAction(try XCTUnwrap(unlock.action), to: unlock.target, from: unlock))
        XCTAssertEqual(chrome.fixSizeButton.state, .off)
        let updated = fixed.makeContextMenu(link: nil)
        XCTAssertEqual(updated.items.first { $0.tag == TerminalAction.fixSize.rawValue }?.state, .off)
        XCTAssertNotEqual(try grid(fixed, label: "fixed-unlocked"), initialGrid)
        XCTAssertEqual(terminal.convert(terminal.bounds, to: nil).size, terminal.bounds.size)
    }

    @MainActor
    func testProfileCellWidthUpdatesLivePTYWithoutChangingFontOrRows() throws {
        _ = NSApplication.shared
        let paths = PathConfiguration.current
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        PathConfiguration.current = PathConfiguration(applicationSupport: folder)
        defer {
            PathConfiguration.current = paths
            try? FileManager.default.removeItem(at: folder)
        }
        let profiles = ProfileStore()
        var profile = profiles.createProfile(name: "Cell width")
        profile.showScrollbar = false
        try profiles.update(profile, id: profile.id)
        let panel = TerminalViewController(state: TerminalState(profileID: profile.id, directory: folder.path),
                                           profiles: profiles, settings: AppSettings())
        _ = panel.view
        let view = try XCTUnwrap(panel.terminalView as? TerminalView)
        view.setFrameSize(try XCTUnwrap(panel.viewSize(columns: 80, rows: 24)))
        panel.overrideCommand = "/bin/sh"
        try panel.start()
        defer { panel.terminate() }
        XCTAssertEqual(panel.columns, 80)
        XCTAssertEqual(panel.rows, 24)
        let width = view.caretFrame.width
        let font = view.font

        profile.cellWidthScale = 2
        try profiles.update(profile, id: profile.id)
        XCTAssertTrue(waitFor { panel.columns == 40 })
        XCTAssertEqual(panel.rows, 24)
        XCTAssertEqual(view.caretFrame.width, width * 2, accuracy: 1)
        XCTAssertEqual(view.font, font)

        let marker = folder.appendingPathComponent("stty")
        let input: NSTextInputClient = view
        input.insertText("stty size > " + Bookmark.quote(marker.path) + "\r",
                         replacementRange: NSRange(location: NSNotFound, length: 0))
        XCTAssertTrue(waitFor { (try? Data(contentsOf: marker).isEmpty) == false })
        XCTAssertEqual(try String(contentsOf: marker, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines),
                       "24 40")

        profile.cellWidthScale = 1
        try profiles.update(profile, id: profile.id)
        XCTAssertTrue(waitFor { panel.columns == 80 })
    }

    @MainActor
    func testAmbiguousWidthProfileAppliesAtPTYLaunchAndReset() throws {
        _ = NSApplication.shared
        let paths = PathConfiguration.current
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        PathConfiguration.current = PathConfiguration(applicationSupport: folder)
        defer {
            PathConfiguration.current = paths
            try? FileManager.default.removeItem(at: folder)
        }
        let profiles = ProfileStore()
        var profile = profiles.createProfile(name: "Ambiguous width")
        profile.cjkUtf8AmbiguousWidth = .wide
        try profiles.update(profile, id: profile.id)

        let panel = TerminalViewController(state: TerminalState(profileID: profile.id, directory: folder.path),
                                           profiles: profiles, settings: AppSettings())
        _ = panel.view
        let view = try XCTUnwrap(panel.terminalView as? TerminalView)
        view.setFrameSize(try XCTUnwrap(panel.viewSize(columns: 40, rows: 10)))
        let terminal = view.getTerminal()
        let sample = "·Ω界e\u{0301}Z"
        panel.overrideCommand = "/bin/sh -c " + Bookmark.quote("printf '%s' " + Bookmark.quote(sample) + "; read wait")
        try panel.start()
        defer { panel.terminate() }

        XCTAssertTrue(waitFor { terminal.getCharData(col: 7, row: 0)?.getCharacter() == "Z" })
        XCTAssertEqual(terminal.getCharData(col: 0, row: 0)?.width, 2)
        XCTAssertEqual(terminal.getCharData(col: 2, row: 0)?.width, 2)
        XCTAssertEqual(terminal.getCharData(col: 4, row: 0)?.width, 2)
        XCTAssertEqual(terminal.getCharacter(col: 6, row: 0), "é")

        profile.cjkUtf8AmbiguousWidth = .narrow
        try profiles.update(profile, id: profile.id)
        view.feed(text: "\r\n" + sample)
        XCTAssertEqual(terminal.getCharData(col: 7, row: 1)?.getCharacter(), "Z")
        panel.perform(.resetAndClear)
        view.feed(text: sample)
        XCTAssertEqual(terminal.getCharData(col: 0, row: 0)?.width, 1)
        XCTAssertEqual(terminal.getCharData(col: 1, row: 0)?.width, 1)
        XCTAssertEqual(terminal.getCharData(col: 2, row: 0)?.width, 2)
        XCTAssertEqual(terminal.getCharData(col: 5, row: 0)?.getCharacter(), "Z")

        profile.encoding = "ISO-8859-1"
        profile.cjkUtf8AmbiguousWidth = .wide
        try profiles.update(profile, id: profile.id)
        panel.perform(.resetAndClear)
        view.feed(text: "·Z")
        XCTAssertEqual(terminal.getCharData(col: 1, row: 0)?.getCharacter(), "Z")
    }

    @MainActor
    func testWordSelectionUsesProfileExceptionsAndSoftWraps() throws {
        _ = NSApplication.shared
        let paths = PathConfiguration.current
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        PathConfiguration.current = PathConfiguration(applicationSupport: folder)
        defer {
            PathConfiguration.current = paths
            try? FileManager.default.removeItem(at: folder)
        }
        let profiles = ProfileStore()
        var profile = profiles.createProfile(name: "Word selection")
        let panel = TerminalViewController(state: TerminalState(profileID: profile.id, directory: folder.path),
                                           profiles: profiles, settings: AppSettings())
        _ = panel.view
        let view = try XCTUnwrap(panel.terminalView as? TerminalView)
        view.setFrameSize(try XCTUnwrap(panel.viewSize(columns: 30, rows: 10)))
        let terminal = view.getTerminal()

        func select(_ col: Int, row: Int = 0) -> String {
            view.selection.selectWordOrExpression(at: Position(col: col, row: row), in: terminal.buffer)
            return view.selection.getSelectedText()
        }
        view.feed(text: "-foo_bar/baz@qux")
        XCTAssertEqual(select(0), "-foo_bar/baz")
        view.selection.dragExtend(bufferPosition: Position(col: 12, row: 0))
        XCTAssertEqual(view.selection.getSelectedText(), "-foo_bar/baz@")
        XCTAssertEqual(select(8), "-foo_bar/baz")
        XCTAssertEqual(select(12), "@")

        profile.selectByWordChars = "@"
        try profiles.update(profile, id: profile.id)
        XCTAssertEqual(select(4), "_")
        XCTAssertEqual(select(12), "baz@qux")
        view.selection.dragExtend(bufferPosition: Position(col: 2, row: 0))
        XCTAssertEqual(view.selection.getSelectedText(), "foo_bar/baz@qux")

        profile.selectByWordChars = ""
        try profiles.update(profile, id: profile.id)
        XCTAssertEqual(select(13), "qux")

        panel.perform(.resetAndClear)
        view.setFrameSize(try XCTUnwrap(panel.viewSize(columns: 10, rows: 10)))
        view.feed(text: "abcdefghijkl\r\n界x")
        XCTAssertEqual(select(2), "abcdefghijkl")
        XCTAssertEqual(select(1, row: 1), "abcdefghijkl")
        XCTAssertEqual(select(1, row: 2), "界x")
    }

    @MainActor
    func testProfileBoldAndBlinkRenderingPolicies() throws {
        _ = NSApplication.shared
        let paths = PathConfiguration.current
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        PathConfiguration.current = PathConfiguration(applicationSupport: folder)
        defer {
            PathConfiguration.current = paths
            try? FileManager.default.removeItem(at: folder)
        }
        let profiles = ProfileStore()
        var profile = profiles.createProfile(name: "Rendering")
        profile.useThemeColors = false
        profile.foregroundColor = "#FFFFFF"
        profile.boldColorSet = true
        profile.boldColor = "#00FF00"
        profile.palette[1] = "#440000"
        profile.palette[9] = "#FF0000"
        profile.boldIsBright = true
        try profiles.update(profile, id: profile.id)

        let panel = TerminalViewController(state: TerminalState(profileID: profile.id, directory: folder.path),
                                           profiles: profiles, settings: AppSettings())
        _ = panel.view
        let view = try XCTUnwrap(panel.terminalView as? TerminalView)
        view.setFrameSize(try XCTUnwrap(panel.viewSize(columns: 40, rows: 10)))
        let terminal = view.getTerminal()
        let command = #"printf 'N\033[1mB\033[31mL\033[38;5;1mI\033[91mH\033[39;7mR\033[0;5mS'; read wait"#
        panel.overrideCommand = "/bin/sh -c " + Bookmark.quote(command)
        try panel.start()
        defer { panel.terminate() }
        XCTAssertTrue(waitFor { terminal.getCharacter(col: 6, row: 0) == "S" })

        func attributes(_ col: Int) throws -> [NSAttributedString.Key: Any] {
            let cell = try XCTUnwrap(terminal.getCharData(col: col, row: 0))
            return try XCTUnwrap(view.renderedAttributes(for: cell.attribute))
        }
        func red(_ col: Int) throws -> CGFloat {
            let color = try XCTUnwrap(try attributes(col)[.foregroundColor] as? NSColor)
            return try XCTUnwrap(color.usingColorSpace(.sRGB)).redComponent
        }
        XCTAssertEqual(try red(0), 1, accuracy: 0.02)
        XCTAssertEqual(try red(1), 0, accuracy: 0.02)
        XCTAssertEqual(try red(2), 1, accuracy: 0.02)
        XCTAssertEqual(try red(3), 68.0 / 255, accuracy: 0.02)
        XCTAssertEqual(try red(4), 1, accuracy: 0.02)
        let inverse = try XCTUnwrap(try attributes(5)[.backgroundColor] as? NSColor)
        XCTAssertEqual(try XCTUnwrap(inverse.usingColorSpace(.sRGB)).greenComponent, 1, accuracy: 0.02)
        XCTAssertNotEqual(try attributes(0)[.font] as? NSFont, try attributes(1)[.font] as? NSFont)
        XCTAssertTrue(terminal.getCharData(col: 6, row: 0)?.attribute.style.contains(.blink) == true)

        let blinkModes: [(TextBlinkMode, Bool, Bool)] = [
            (.never, false, false), (.focused, true, false), (.unfocused, false, true), (.always, true, true),
        ]
        for (mode, focused, unfocused) in blinkModes {
            profile.textBlinkMode = mode
            try profiles.update(profile, id: profile.id)
            XCTAssertEqual(view.textBlinkPolicy.allowsBlinking(focused: true), focused)
            XCTAssertEqual(view.textBlinkPolicy.allowsBlinking(focused: false), unfocused)
        }

        profile.allowBold = false
        profile.boldIsBright = false
        try profiles.update(profile, id: profile.id)
        XCTAssertEqual(try attributes(0)[.font] as? NSFont, try attributes(1)[.font] as? NSFont)
        XCTAssertEqual(try red(1), 0, accuracy: 0.02)
        XCTAssertEqual(try red(2), 68.0 / 255, accuracy: 0.02)
        XCTAssertEqual(try red(4), 1, accuracy: 0.02)
        profile.boldColorSet = false
        try profiles.update(profile, id: profile.id)
        XCTAssertEqual(try red(1), 1, accuracy: 0.02)
    }

    @MainActor
    func testPrimarySelectionAndStyledHTMLUseIndependentClipboardPaths() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TILIX_RUN_APPKIT_SMOKE"] == "1")
        _ = NSApplication.shared
        let paths = PathConfiguration.current
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        PathConfiguration.current = PathConfiguration(applicationSupport: folder)
        let suite = "Milix.Tests.ClipboardPaths." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer {
            defaults.removePersistentDomain(forName: suite)
            PathConfiguration.current = paths
            try? FileManager.default.removeItem(at: folder)
        }
        let board = NSPasteboard.general
        let previous = (board.pasteboardItems ?? []).map { item in
            let snapshot = NSPasteboardItem()
            for type in item.types {
                if let data = item.data(forType: type) { snapshot.setData(data, forType: type) }
            }
            return snapshot
        }
        var ownedChangeCount = board.changeCount
        defer {
            if board.changeCount == ownedChangeCount {
                board.clearContents()
                if !previous.isEmpty { board.writeObjects(previous) }
            }
        }
        let settings = AppSettings(defaults: defaults)
        settings.copyOnSelect = false
        let profiles = ProfileStore()
        let source = TerminalViewController(state: TerminalState(profileID: profiles.defaultProfileID, directory: folder.path),
                                            profiles: profiles, settings: settings)
        let target = TerminalViewController(state: TerminalState(profileID: profiles.defaultProfileID, directory: folder.path),
                                            profiles: profiles, settings: settings)
        defer { source.terminate(); target.terminate() }
        let selected = "B<&界"
        let printed = #"printf '\033[1;3;4;38;2;18;52;86;48;2;171;205;239m%s\033[0m!' "#
            + Bookmark.quote(selected) + "; read wait"
        source.overrideCommand = "/bin/sh -c " + Bookmark.quote(printed)
        try source.start()
        let view = try XCTUnwrap(source.terminalView as? TerminalView)
        XCTAssertTrue(waitFor { view.getTerminal().getCharacter(col: 5, row: 0) == "!" })

        board.clearContents()
        board.setString("normal clipboard", forType: .string)
        ownedChangeCount = board.changeCount
        view.selection.setSelection(start: Position(col: 0, row: 0), end: Position(col: 5, row: 0))
        XCTAssertEqual(board.string(forType: .string), "normal clipboard")
        view.selection.selectNone()

        let result = folder.appendingPathComponent("pasted")
        let command = #"IFS= read -r first; IFS= read -r second; IFS= read -r third; printf '%s\n%s\n%s' "$first" "$second" "$third" > "#
            + Bookmark.quote(result.path)
        target.overrideCommand = "/bin/sh -c " + Bookmark.quote(command)
        try target.start()
        let input = try XCTUnwrap(target.terminalView as? NSTextInputClient)
        let actions: [TerminalAction] = [.paste, .pastePrimary]
        for action in actions {
            target.perform(action)
            input.insertText("\r", replacementRange: NSRange(location: NSNotFound, length: 0))
        }
        let event = try XCTUnwrap(CGEvent(mouseEventSource: nil, mouseType: .otherMouseDown,
                                           mouseCursorPosition: .zero, mouseButton: .center))
        target.terminalView.otherMouseDown(with: try XCTUnwrap(NSEvent(cgEvent: event)))
        input.insertText("\r", replacementRange: NSRange(location: NSNotFound, length: 0))
        XCTAssertTrue(waitFor {
            (try? String(contentsOf: result, encoding: .utf8)) == ["normal clipboard", selected, selected].joined(separator: "\n")
        })
        XCTAssertEqual(board.string(forType: .string), "normal clipboard")

        view.selection.setSelection(start: Position(col: 0, row: 0), end: Position(col: 5, row: 0))
        source.perform(.copyAsHTML)
        ownedChangeCount = board.changeCount
        XCTAssertEqual(board.string(forType: .string), selected)
        let html = try XCTUnwrap(board.string(forType: .html))
        for expected in ["color:#123456", "background-color:#abcdef", "font-weight:bold",
                         "font-style:italic", "text-decoration-line:underline", "B&lt;&amp;界"] {
            XCTAssertTrue(html.contains(expected), html)
        }
    }

    @MainActor
    func testRightClickReportsToLivePTYAndModifiersOpenTerminalMenu() throws {
        let paths = PathConfiguration.current
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        PathConfiguration.current = PathConfiguration(applicationSupport: folder)
        defer {
            PathConfiguration.current = paths
            try? FileManager.default.removeItem(at: folder)
        }
        _ = NSApplication.shared
        let profiles = ProfileStore()
        let panel = TerminalViewController(state: TerminalState(profileID: profiles.defaultProfileID, directory: folder.path),
                                           profiles: profiles, settings: AppSettings())
        defer { panel.terminate() }
        _ = panel.view
        let view = try XCTUnwrap(panel.terminalView as? TerminalView)
        view.setFrameSize(try XCTUnwrap(panel.viewSize(columns: 40, rows: 10)))
        let marker = folder.appendingPathComponent("mouse")
        let command = #"stty raw -echo; printf '\033[?1000;1006h'; cat > "# + Bookmark.quote(marker.path)
        panel.overrideCommand = "/bin/sh -c " + Bookmark.quote(command)
        let point = NSPoint(x: 2, y: view.bounds.height - 2)
        func event(_ type: CGEventType, modifiers: CGEventFlags = []) throws -> NSEvent {
            let mouse = try XCTUnwrap(CGEvent(mouseEventSource: nil, mouseType: type,
                                             mouseCursorPosition: point, mouseButton: .right))
            mouse.flags = modifiers
            return try XCTUnwrap(NSEvent(cgEvent: mouse))
        }
        XCTAssertNotNil(view.menu(for: try event(.rightMouseDown)))
        try panel.start()
        XCTAssertTrue(waitFor { view.getTerminal().mouseMode == .vt200 })
        XCTAssertNotNil(view.menu(for: try event(.rightMouseDown, modifiers: .maskShift)))
        XCTAssertNotNil(view.menu(for: try event(.rightMouseDown, modifiers: .maskControl)))
        XCTAssertNotNil(view.menu(for: try event(.rightMouseDown, modifiers: .maskAlternate)))

        let down = try event(.rightMouseDown)
        XCTAssertNil(view.menu(for: down))
        view.rightMouseDown(with: down)
        view.rightMouseUp(with: try event(.rightMouseUp))
        let expected = Data("\u{1B}[<2;1;1M\u{1B}[<2;1;1m".utf8)
        XCTAssertTrue(waitFor { (try? Data(contentsOf: marker)) == expected })
        XCTAssertEqual(try Data(contentsOf: marker).map(Int.init), expected.map(Int.init))
    }

    @MainActor
    func testRewrapProfileControlsResizeOfLivePTYOutput() throws {
        _ = NSApplication.shared
        let paths = PathConfiguration.current
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        PathConfiguration.current = PathConfiguration(applicationSupport: folder)
        defer {
            PathConfiguration.current = paths
            try? FileManager.default.removeItem(at: folder)
        }
        let profiles = ProfileStore()
        var profile = profiles.createProfile(name: "Resize")
        let settings = AppSettings()
        let marker = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"

        for enabled in [true, false] {
            profile.rewrapOnResize = enabled
            try profiles.update(profile, id: profile.id)
            let panel = TerminalViewController(state: TerminalState(profileID: profile.id, directory: ""), profiles: profiles, settings: settings)
            _ = panel.view
            let view = try XCTUnwrap(panel.terminalView as? TerminalView)
            let terminal = view.getTerminal()
            view.setFrameSize(try XCTUnwrap(panel.viewSize(columns: 44, rows: 10)))
            panel.overrideCommand = "/bin/sh -c " + Bookmark.quote("printf '%s\\n' " + Bookmark.quote(marker) + "; read wait")
            try panel.start()
            defer { panel.terminate() }
            XCTAssertTrue(waitFor { terminal.getCharData(col: 35, row: 0)?.getCharacter() == "Z" })

            view.setFrameSize(try XCTUnwrap(panel.viewSize(columns: 20, rows: 10)))
            XCTAssertEqual(terminal.cols, 20)
            XCTAssertEqual(terminal.getLine(row: 1)?.isWrapped, enabled)
            view.setFrameSize(try XCTUnwrap(panel.viewSize(columns: 30, rows: 10)))
            view.setFrameSize(try XCTUnwrap(panel.viewSize(columns: 44, rows: 10)))
            XCTAssertEqual(terminal.getCharData(col: 35, row: 0)?.getCharacter(), "Z")
        }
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
                && window.title.contains("Milix smoke title")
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
        pasteboard.setString("printf '%s' reviewed > '" + reviewed.path + "'\n:", forType: .string)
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
        cursorView.feed(text: "\u{1B}[H\u{1B}[2Kops@example.net.")
        let mailMenu = try XCTUnwrap(cursorView.menu(for: mouse(.rightMouseDown, at: linkPoint)))
        let copyMail = try XCTUnwrap(mailMenu.items.first { $0.title == UIStrings.text("Copy Link Address") })
        XCTAssertTrue(app.sendAction(try XCTUnwrap(copyMail.action), to: copyMail.target, from: copyMail))
        ownedChangeCount = pasteboard.changeCount
        XCTAssertEqual(pasteboard.string(forType: .string), "ops@example.net")
        let originalLinkProfile = profiles.profile(id: cursorProfile.id)
        var scaledLinkProfile = originalLinkProfile
        scaledLinkProfile.cellWidthScale = 1.75
        scaledLinkProfile.cellHeightScale = 1.25
        try profiles.update(scaledLinkProfile, id: scaledLinkProfile.id)
        let cell = cursorView.caretFrame.size
        cursorView.feed(text: "\u{1B}[2;1H\u{1B}[2K" + String(repeating: " ", count: 16)
                        + "\u{1B}]8;;\(link)\u{7}Milix\u{1B}]8;;\u{7}")
        cursorView.scrollTo(row: Int.max)
        let scaledPoint = cursorView.convert(NSPoint(x: cell.width * 18.5, y: cursorView.bounds.maxY - cell.height * 1.5), to: nil)
        let scaledMenu = try XCTUnwrap(cursorView.menu(for: mouse(.rightMouseDown, at: scaledPoint)))
        let scaledLink = try XCTUnwrap(scaledMenu.items.first?.representedObject as? TerminalMenuLink)
        XCTAssertEqual(scaledLink.address, link)
        try profiles.update(originalLinkProfile, id: originalLinkProfile.id)
        cursorView.feed(text: "\u{1B}[3;1H\u{1B}[2K\u{1B}[?2501l\u{1B}[2 k"
                        + "\u{1B}]8;;\(link)\u{7}שלום\u{1B}]8;;\u{7}")
        let bidiCell = cursorView.caretFrame.size
        // The RTL run can start at the left margin or align to the right.
        // Logical column zero must be at a different visual column in either layout.
        let visualColumn = try XCTUnwrap((1..<cursorView.getTerminal().cols).first { column in
            let point = NSPoint(x: bidiCell.width * (CGFloat(column) + 0.5),
                                y: cursorView.bounds.maxY - bidiCell.height * 2.5)
            return cursorView.screenCell(at: point)?.col == 0
        })
        let rtlPoint = cursorView.convert(NSPoint(x: bidiCell.width * (CGFloat(visualColumn) + 0.5),
                                                  y: cursorView.bounds.maxY - bidiCell.height * 2.5), to: nil)
        let rtlMenu = try XCTUnwrap(cursorView.menu(for: mouse(.rightMouseDown, at: rtlPoint)))
        XCTAssertEqual((rtlMenu.items.first?.representedObject as? TerminalMenuLink)?.address, link)
        cursorView.feed(text: "\u{1B}[1;1H\u{1B}[1 k\u{1B}[?2501h")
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
    func testSynchronizedKeysUseEachPTYsCursorModeAndEraseBinding() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TILIX_RUN_APPKIT_SMOKE"] == "1")
        _ = NSApplication.shared
        let paths = PathConfiguration.current
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        PathConfiguration.current = PathConfiguration(applicationSupport: folder)
        defer { PathConfiguration.current = paths; try? FileManager.default.removeItem(at: folder) }
        let suite = "Milix.SyncKeys." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = AppSettings(defaults: defaults)
        let profiles = ProfileStore()
        var recipient = profiles.createProfile(name: "Recipient")
        recipient.backspaceBinding = .asciiBackspace
        try profiles.update(recipient, id: recipient.id)
        let factory = DefaultTerminalFactory(profiles: profiles, settings: settings)
        let session = SessionController(profileID: profiles.defaultProfileID, workingDirectory: folder.path,
                                        factory: factory, settings: settings)
        let source = try XCTUnwrap(session.activeTerminal)
        session.addTerminal(relativeTo: source.uuid, orientation: .horizontal, side: .after,
                            state: TerminalState(profileID: recipient.id, directory: folder.path))
        let target = try XCTUnwrap(session.activeTerminal)
        let sourceFile = folder.appendingPathComponent("source")
        let targetFile = folder.appendingPathComponent("target")
        source.overrideCommand = "/bin/sh -c " + Bookmark.quote("stty raw -echo; exec cat > " + Bookmark.quote(sourceFile.path))
        target.overrideCommand = "/bin/sh -c " + Bookmark.quote(#"stty raw -echo; printf '\033[?1h'; exec cat > "# + Bookmark.quote(targetFile.path))
        let window = NSWindow(contentRect: .init(x: 0, y: 0, width: 720, height: 390),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.contentViewController = session
        if let screen = try AppKitSmokeDisplay.selected() { window.keepOnScreen(screen) }
        window.orderFrontRegardless()
        defer { session.terminate(); window.orderOut(nil) }
        try AppKitSmokeDisplay.assertPlacement(window)
        session.start()
        session.synchronizeInput = true
        XCTAssertTrue(window.makeFirstResponder(source.terminalView))
        let targetView = try XCTUnwrap(target.terminalView as? TerminalView)
        XCTAssertTrue(waitFor {
            targetView.getTerminal().applicationCursor
                && [sourceFile, targetFile].allSatisfy { FileManager.default.fileExists(atPath: $0.path) }
        })
        let shortcuts = ShortcutManager(settings: settings, profiles: profiles) { nil }
        func key(_ code: UInt16, _ characters: String, type: NSEvent.EventType = .keyDown) throws -> NSEvent {
            try XCTUnwrap(NSEvent.keyEvent(with: type, location: .zero, modifierFlags: [], timestamp: 0,
                                          windowNumber: window.windowNumber, context: nil,
                                          characters: characters, charactersIgnoringModifiers: characters,
                                          isARepeat: false, keyCode: code))
        }
        let up = try key(126, "\u{F700}")
        source.terminalView.keyDown(with: up)
        // Page Up scrolls locally in normal mode, but the other pane sends it to the application.
        source.terminalView.keyDown(with: try key(116, "\u{F72C}"))
        XCTAssertNil(shortcuts.handleKeyEvent(try key(51, "\u{7F}")))
        XCTAssertTrue(waitFor {
            ((try? Data(contentsOf: sourceFile))?.count ?? 0) >= 4
                && ((try? Data(contentsOf: targetFile))?.count ?? 0) >= 8
        })
        XCTAssertEqual(try Data(contentsOf: sourceFile), Data([27, 91, 65, 127]))
        let targetBytes = Data([27, 79, 65, 27, 91, 53, 126, 8])
        XCTAssertEqual(try Data(contentsOf: targetFile), targetBytes)

        targetView.feed(text: "\u{1B}[>2u")
        XCTAssertTrue(targetView.getTerminal().keyboardEnhancementFlags.contains(.reportEvents))
        source.terminalView.keyUp(with: try key(126, "\u{F700}", type: .keyUp))
        let releaseBytes = Data("\u{1B}[1;1:3A".utf8)
        XCTAssertTrue(waitFor { ((try? Data(contentsOf: targetFile))?.count ?? 0) >= targetBytes.count + releaseBytes.count })
        XCTAssertEqual(try Data(contentsOf: targetFile), targetBytes + releaseBytes)
        let sourceBytes = Data([27, 91, 65, 127])
        XCTAssertEqual(try Data(contentsOf: sourceFile), sourceBytes)

        targetView.feed(text: "\u{1B}[=3u")
        func controlA(_ type: NSEvent.EventType) throws -> NSEvent {
            try XCTUnwrap(NSEvent.keyEvent(with: type, location: .zero, modifierFlags: .control, timestamp: 0,
                                          windowNumber: window.windowNumber, context: nil,
                                          characters: "\u{1}", charactersIgnoringModifiers: "a",
                                          isARepeat: false, keyCode: 0))
        }
        source.terminalView.keyDown(with: try controlA(.keyDown))
        source.terminalView.keyUp(with: try controlA(.keyUp))
        let kittyBytes = targetBytes + releaseBytes + Data("\u{1B}[97;5u\u{1B}[97;5:3u".utf8)
        XCTAssertTrue(waitFor {
            ((try? Data(contentsOf: sourceFile))?.count ?? 0) >= sourceBytes.count + 1
                && ((try? Data(contentsOf: targetFile))?.count ?? 0) >= kittyBytes.count
        })
        XCTAssertEqual(try Data(contentsOf: sourceFile), sourceBytes + Data([1]))
        XCTAssertEqual(try Data(contentsOf: targetFile), kittyBytes)

        targetView.feed(text: "\u{1B}[=11u")
        for (code, characters) in [(UInt16(36), "\r"), (48, "\t"), (53, "\u{1B}")] {
            source.terminalView.keyDown(with: try key(code, characters))
            source.terminalView.keyUp(with: try key(code, characters, type: .keyUp))
        }
        let legacySpecialKeys = sourceBytes + Data([1, 13, 9, 27])
        let kittySpecialKeys = kittyBytes + Data("\u{1B}[13u\u{1B}[13;1:3u\u{1B}[9u\u{1B}[9;1:3u\u{1B}[27u\u{1B}[27;1:3u".utf8)
        XCTAssertTrue(waitFor {
            ((try? Data(contentsOf: sourceFile))?.count ?? 0) >= legacySpecialKeys.count
                && ((try? Data(contentsOf: targetFile))?.count ?? 0) >= kittySpecialKeys.count
        })
        XCTAssertEqual(try Data(contentsOf: sourceFile), legacySpecialKeys)
        XCTAssertEqual(try Data(contentsOf: targetFile), kittySpecialKeys)

        func optionA(_ type: NSEvent.EventType) throws -> NSEvent {
            try XCTUnwrap(NSEvent.keyEvent(with: type, location: .zero, modifierFlags: [.option], timestamp: 0,
                                          windowNumber: window.windowNumber, context: nil,
                                          characters: "å", charactersIgnoringModifiers: "a",
                                          isARepeat: false, keyCode: 0))
        }
        source.terminalView.keyDown(with: try optionA(.keyDown))
        source.terminalView.keyUp(with: try optionA(.keyUp))
        let legacyMeta = legacySpecialKeys + Data("\u{1B}a".utf8)
        let kittyMeta = kittySpecialKeys + Data("\u{1B}[97;3u\u{1B}[97;3:3u".utf8)
        XCTAssertTrue(waitFor {
            (try? Data(contentsOf: sourceFile)) == legacyMeta && (try? Data(contentsOf: targetFile)) == kittyMeta
        })
        XCTAssertEqual(try Data(contentsOf: sourceFile), legacyMeta)
        XCTAssertEqual(try Data(contentsOf: targetFile), kittyMeta)

        let sourceView = try XCTUnwrap(source.terminalView as? TerminalView)
        targetView.feed(text: "\u{1B}[=27u")
        let replacement = NSRange(location: NSNotFound, length: 0)
        sourceView.insertText("é", replacementRange: replacement)
        let literalCommit = Data("é".utf8)
        let kittyCommit = Data("\u{1B}[0;;233u".utf8)
        XCTAssertTrue(waitFor {
            (try? Data(contentsOf: sourceFile)) == legacyMeta + literalCommit
                && (try? Data(contentsOf: targetFile)) == kittyMeta + kittyCommit
        })

        targetView.feed(text: "\u{1B}[=0u")
        sourceView.feed(text: "\u{1B}[=27u")
        sourceView.insertText("é", replacementRange: replacement)
        XCTAssertTrue(waitFor {
            (try? Data(contentsOf: sourceFile)) == legacyMeta + literalCommit + kittyCommit
                && (try? Data(contentsOf: targetFile)) == kittyMeta + kittyCommit + literalCommit
        })

        sourceView.feed(text: "\u{1B}[=0u")
        targetView.feed(text: "\u{1B}[=11u")
        source.terminalView.keyDown(with: try key(0, "a"))
        source.terminalView.keyUp(with: try key(0, "a", type: .keyUp))
        XCTAssertTrue(waitFor {
            (try? Data(contentsOf: sourceFile)) == legacyMeta + literalCommit + kittyCommit + Data("a".utf8)
                && (try? Data(contentsOf: targetFile)) == kittyMeta + kittyCommit + literalCommit
                    + Data("\u{1B}[97u\u{1B}[97;1:3u".utf8)
        })

        func shift(_ modifiers: NSEvent.ModifierFlags) throws -> NSEvent {
            try XCTUnwrap(NSEvent.keyEvent(with: .flagsChanged, location: .zero, modifierFlags: modifiers,
                                          timestamp: 0, windowNumber: window.windowNumber, context: nil,
                                          characters: "", charactersIgnoringModifiers: "",
                                          isARepeat: false, keyCode: 56))
        }
        sourceView.flagsChanged(with: try shift(.shift))
        sourceView.flagsChanged(with: try shift([]))
        XCTAssertTrue(waitFor {
            (try? Data(contentsOf: sourceFile)) == legacyMeta + literalCommit + kittyCommit + Data("a".utf8)
                && (try? Data(contentsOf: targetFile)) == kittyMeta + kittyCommit + literalCommit
                    + Data("\u{1B}[97u\u{1B}[97;1:3u\u{1B}[57441;2u\u{1B}[57441;1:3u".utf8)
        })

        for readOnlyPane in [source, target] {
            sourceView.feed(text: "\u{1B}[?1h")
            targetView.feed(text: "\u{1B}[?1h")
            readOnlyPane.isReadOnly = true
            source.perform(.resetAndClear)
            XCTAssertFalse(sourceView.getTerminal().applicationCursor)
            XCTAssertFalse(targetView.getTerminal().applicationCursor)
            readOnlyPane.isReadOnly = false
        }

        settings.copyOnSelect = false
        settings.passwordIncludeReturn = false
        settings.pasteAdvancedDefault = true
        settings.pasteStripFirstChar = true
        let previousSource = try Data(contentsOf: sourceFile)
        let previousTarget = try Data(contentsOf: targetFile)
        sourceView.feed(text: "\u{1B}[?2004h")
        targetView.feed(text: "\u{1B}[?2004h")
        let text = "paste-sample"
        sourceView.feed(text: text)
        sourceView.selection.setSelection(start: Position(col: 0, row: 0),
                                          end: Position(col: text.count, row: 0))
        XCTAssertEqual(TerminalViewController.primarySelection, text)
        source.insertPassword("synthetic-test-secret")
        source.perform(.pastePrimary)
        let sourcePaste = previousSource + Data(("synthetic-test-secret\u{1B}[200~" + text + "\u{1B}[201~").utf8)
        let targetPaste = previousTarget + Data(text.utf8)
        XCTAssertTrue(waitFor {
            (try? Data(contentsOf: sourceFile)) == sourcePaste && (try? Data(contentsOf: targetFile)) == targetPaste
        })
        XCTAssertEqual(try Data(contentsOf: sourceFile), sourcePaste)
        XCTAssertEqual(try Data(contentsOf: targetFile), targetPaste)

        target.synchronizeInputOverride = false
        targetView.feed(text: "\u{1B}[?1h")
        source.perform(.resetAndClear)
        XCTAssertTrue(targetView.getTerminal().applicationCursor)
    }

    @MainActor
    func testSendTextTriggerWritesOnlyToItsOwnPTY() throws {
        _ = NSApplication.shared
        let paths = PathConfiguration.current
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        PathConfiguration.current = PathConfiguration(applicationSupport: folder)
        defer { PathConfiguration.current = paths; try? FileManager.default.removeItem(at: folder) }

        let suite = "Milix.Tests.TriggerInput." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = AppSettings(defaults: defaults)
        settings.triggers = ["^TRIGGER (.+)$,SendText,reply:$1\t"]
        let profiles = ProfileStore()
        let session = SessionController(profileID: profiles.defaultProfileID, workingDirectory: folder.path,
                                        factory: DefaultTerminalFactory(profiles: profiles, settings: settings),
                                        settings: settings)
        let source = try XCTUnwrap(session.activeTerminal)
        session.addTerminal(relativeTo: source.uuid, orientation: .horizontal, side: .after,
                            state: TerminalState(profileID: profiles.defaultProfileID, directory: folder.path))
        let recipient = try XCTUnwrap(session.activeTerminal)
        let sourceFile = folder.appendingPathComponent("source")
        let recipientFile = folder.appendingPathComponent("recipient")
        source.overrideCommand = "/bin/sh -c " + Bookmark.quote(
            #"stty raw -echo; printf '\033[?2004hTRIGGER ready\r\n'; exec cat > "# + Bookmark.quote(sourceFile.path))
        recipient.overrideCommand = "/bin/sh -c " + Bookmark.quote(
            "stty raw -echo; exec cat > " + Bookmark.quote(recipientFile.path))
        _ = session.view
        session.synchronizeInput = true
        session.start()
        defer { session.terminate() }

        let expected = Data("reply:ready\t".utf8)
        XCTAssertTrue(waitFor {
            (try? Data(contentsOf: sourceFile)) == expected && FileManager.default.fileExists(atPath: recipientFile.path)
        })
        XCTAssertEqual(try Data(contentsOf: sourceFile), expected)
        XCTAssertEqual(try Data(contentsOf: recipientFile), Data())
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
        let folder = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
        PathConfiguration.current = PathConfiguration(applicationSupport: folder)
        defer {
            PathConfiguration.current = paths
            try? FileManager.default.removeItem(at: folder)
        }

        let profiles = ProfileStore()
        let id = profiles.defaultProfileID
        let changedDirectory = folder.appendingPathComponent("changed", isDirectory: true)
        try FileManager.default.createDirectory(at: changedDirectory, withIntermediateDirectories: true)
        func resolvedDirectory(_ path: String) -> String {
            URL(fileURLWithPath: path, isDirectory: true).resolvingSymlinksInPath().path
        }
        func receiptDirectory(_ url: URL) -> String? {
            guard let content = try? String(contentsOf: url, encoding: .utf8), content.hasSuffix("\n") else { return nil }
            return resolvedDirectory(String(content.dropLast()))
        }
        let reportDirectories = #"cd changed; printf '\033]7;file://localhost%s\a' "$PWD"; printf '\033]7;file://remote.invalid/remote/work\a'; "#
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
            let initialGrid = folder.appendingPathComponent("held-initial-grid")
            let relaunchedGrid = folder.appendingPathComponent("held-relaunched-grid")
            let held = try make(.hold, command: "/bin/sh -c " + Bookmark.quote(
                "stty size > " + Bookmark.quote(initialGrid.path) + "; " + reportDirectories + "exit 7"))
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 640, height: 370),
                                  styleMask: [.titled], backing: .buffered, defer: false)
            window.contentViewController = held
            window.setContentSize(NSSize(width: 640, height: 370))
            if let screen = try AppKitSmokeDisplay.selected() { window.keepOnScreen(screen) }
            window.orderFrontRegardless()
            defer { window.orderOut(nil) }
            try AppKitSmokeDisplay.assertPlacement(window)
            window.contentView?.layoutSubtreeIfNeeded()
            let terminalSize = held.terminalView.bounds.size
            try held.start()
            XCTAssertTrue(waitFor { held.exitMessage == UIStrings.format("Process exited with status %d", 7) })
            XCTAssertFalse(held.isRunning)
            XCTAssertEqual(held.snapshot().uuid, "saved-id")
            XCTAssertEqual(resolvedDirectory(held.snapshot().directory), resolvedDirectory(changedDirectory.path))
            XCTAssertEqual(held.currentDirectory, "/remote/work")
            let receipt = folder.appendingPathComponent("held-relaunch-directory")
            window.contentView?.layoutSubtreeIfNeeded()
            XCTAssertEqual(held.terminalView.bounds.size, terminalSize)
            let chrome = try XCTUnwrap(held.view as? TerminalChromeView)
            XCTAssertFalse(chrome.relaunchButton.isHiddenOrHasHiddenAncestor)
            XCTAssertFalse(chrome.relaunchButton.frame.isEmpty)
            held.overrideCommand = "/bin/sh -c " + Bookmark.quote(
                "stty size > " + Bookmark.quote(relaunchedGrid.path) + "; pwd > " + Bookmark.quote(receipt.path) + "; exit 12")
            chrome.relaunchButton.performClick(nil)
            XCTAssertTrue(waitFor { held.exitMessage == UIStrings.format("Process exited with status %d", 12) })
            XCTAssertEqual(receiptDirectory(receipt), resolvedDirectory(folder.path))
            let originalGrid = try Data(contentsOf: initialGrid)
            XCTAssertFalse(originalGrid.isEmpty)
            XCTAssertEqual(try Data(contentsOf: relaunchedGrid), originalGrid)
            held.overrideCommand = "/bin/zsh -f -c 'exit 0'"
            held.relaunch()
            XCTAssertTrue(waitFor { held.exitMessage == UIStrings.format("Process exited with status %d", 0) })
        }

        do {
            let marker = folder.appendingPathComponent("restart-marker")
            let path = Bookmark.quote(marker.path)
            let command = "/bin/sh -c " + Bookmark.quote(
                "if test -f " + path + "; then pwd > " + path + "; read value; else touch " + path
                + "; " + reportDirectories + "exit 3; fi")
            let restarting = try make(.restart, command: command)
            try restarting.start()
            XCTAssertTrue(waitFor { receiptDirectory(marker) == resolvedDirectory(folder.path) })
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

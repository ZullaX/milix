// Tests/MilixTests/TerminalEngineProtocolTests.swift
// License: MPL-2.0

import XCTest
@testable import MilixCore
import AppKit

/// A concrete mock implementation used to verify that the protocol
/// can be conformed to and that its API surface is sound.
final class MockTerminalEngine: TerminalEngineProtocol {

    let view: NSView
    let uuid: String

    private var _isRunning = false
    private var _columns = 80
    private var _rows = 24
    private var _windowTitle: String?
    private var _currentDirectory: String?
    private var _isBusy = false
    var selectedText: String?

    var isRunning: Bool { _isRunning }
    var columns: Int { _columns }
    var rows: Int { _rows }
    var windowTitle: String? { _windowTitle }
    var currentDirectory: String? { _currentDirectory }
    var isBusy: Bool { _isBusy }
    var hasSelection: Bool { selectedText != nil }

    var onTitleChange: ((String) -> Void)?
    var onDirectoryChange: ((String) -> Void)?
    var onBell: (() -> Void)?
    var onExit: ((Int32) -> Void)?
    var onRawInput: ((Data) -> Void)?
    private(set) var receivedInput: [Data] = []
    var onCommit: ((String) -> Void)?
    var onSelectionChanged: (() -> Void)?

    init(uuid: String = "mock-001") {
        self.uuid = uuid
        self.view = NSView()
    }

    func spawn(command: [String], workingDirectory: String?, environment: [String: String]) throws {
        _isRunning = true
    }

    func terminate() {
        _isRunning = false
    }

    func feed(_ text: String) {}
    func feed(_ data: Data) { receivedInput.append(data) }

    func setSize(columns: Int, rows: Int) {
        _columns = columns
        _rows = rows
    }

    func applyPalette(_ palette: TerminalColorPalette) {}
    func setFont(_ font: NSFont) {}
    func setCursorShape(_ shape: CursorShape) {}
    func setCursorBlink(_ mode: CursorBlinkMode) {}
    func setScrollbackLines(_ lines: Int) {}
    func scrollToBottom() {}
    func copySelectionToPasteboard() {}
    func pasteFromPasteboard() {}
    func selectAll() {}
    func getSelectedText() -> String? { selectedText }

    func findNext(_ query: TerminalSearchQuery) -> Bool { false }
    func findPrevious(_ query: TerminalSearchQuery) -> Bool { false }
}

// MARK: - Smoke Tests

final class TerminalEngineProtocolTests: XCTestCase {

    func testMockConformsToProtocol() {
        let engine: any TerminalEngineProtocol = MockTerminalEngine(uuid: "test-1")
        XCTAssertEqual(engine.uuid, "test-1")
    }

    func testMockInitialState() {
        let engine = MockTerminalEngine()
        XCTAssertFalse(engine.isRunning)
        XCTAssertFalse(engine.isBusy)
        XCTAssertNil(engine.windowTitle)
        XCTAssertNil(engine.currentDirectory)
        XCTAssertEqual(engine.columns, 80)
        XCTAssertEqual(engine.rows, 24)
        XCTAssertNotNil(engine.view)
    }

    func testMockSpawnTerminatelifecycle() throws {
        let engine = MockTerminalEngine()
        try engine.spawn(
            command: ["/bin/zsh", "-l"],
            workingDirectory: nil,
            environment: ["TERM": "xterm-256color", "COLORTERM": "truecolor"]
        )
        XCTAssertTrue(engine.isRunning)

        engine.terminate()
        XCTAssertFalse(engine.isRunning)
    }

    func testMockFeedAPIsExist() {
        let engine = MockTerminalEngine()
        engine.feed("echo hello\n")
        engine.feed(Data([0x01]))
    }

    func testMockResize() {
        let engine = MockTerminalEngine()
        engine.setSize(columns: 120, rows: 40)
        XCTAssertEqual(engine.columns, 120)
        XCTAssertEqual(engine.rows, 40)
    }

    func testMockCallbacksCanBeSet() {
        let engine = MockTerminalEngine()
        var titleWasSet = false
        engine.onTitleChange = { _ in titleWasSet = true }
        engine.onTitleChange?("New Title")
        XCTAssertTrue(titleWasSet)

        var bellRang = false
        engine.onBell = { bellRang = true }
        engine.onBell?()
        XCTAssertTrue(bellRang)

        var exitedWithCode: Int32?
        engine.onExit = { exitedWithCode = $0 }
        engine.onExit?(0)
        XCTAssertEqual(exitedWithCode, 0)
    }

    func testMockSelectionAPIs() {
        let engine = MockTerminalEngine()
        engine.selectAll()
        engine.selectedText = "selected text"
        XCTAssertTrue(engine.hasSelection)
        XCTAssertEqual(engine.getSelectedText(), "selected text")
        engine.pasteFromPasteboard()
        engine.copySelectionToPasteboard()
    }

    func testMockAppearanceAPIs() {
        let engine = MockTerminalEngine()
        let palette = TerminalColorPalette()
        engine.applyPalette(palette)
        let font = NSFont.monospacedSystemFont(ofSize: 14, weight: .regular)
        engine.setFont(font)
        engine.setCursorShape(.block)
        engine.setCursorBlink(.off)
        engine.setScrollbackLines(1000)
    }

    func testMockSearchAPIs() {
        let engine = MockTerminalEngine()
        let query = TerminalSearchQuery(text: "hello", matchMode: [.caseSensitive])
        XCTAssertFalse(engine.findNext(query))
        XCTAssertFalse(engine.findPrevious(query))
    }

    func testMockSearchQueryConvenienceInitializers() {
        let cs = TerminalSearchQuery.caseSensitive("foo")
        XCTAssertTrue(cs.matchMode.contains(.caseSensitive))

        let ww = TerminalSearchQuery.wholeWord("bar")
        XCTAssertTrue(ww.matchMode.contains(.wholeWord))

        let rx = TerminalSearchQuery.regex("[0-9]+")
        XCTAssertTrue(rx.matchMode.contains(.regularExpression))
    }
}

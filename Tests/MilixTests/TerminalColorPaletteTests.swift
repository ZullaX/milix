// Tests/MilixTests/TerminalColorPaletteTests.swift
// License: MPL-2.0

import XCTest
@testable import MilixCore

final class TerminalColorPaletteTests: XCTestCase {

    // MARK: - Valid "#RRGGBB" Tests

    func testParseHex_RGB_Red() {
        let color = TerminalColor(hex: "#FF0000")
        XCTAssertNotNil(color)
        XCTAssertEqual(color?.r, 1.0)
        XCTAssertEqual(color?.g, 0.0)
        XCTAssertEqual(color?.b, 0.0)
        XCTAssertEqual(color?.a, 1.0)
    }

    func testParseHex_RGB_Green() {
        let color = TerminalColor(hex: "#00FF00")
        XCTAssertNotNil(color)
        XCTAssertEqual(color?.r, 0.0)
        XCTAssertEqual(color?.g, 1.0)
        XCTAssertEqual(color?.b, 0.0)
    }

    func testParseHex_RGB_Blue() {
        let color = TerminalColor(hex: "#0000FF")
        XCTAssertNotNil(color)
        XCTAssertEqual(color?.b, 1.0)
    }

    func testParseHex_RGB_Black() {
        let color = TerminalColor(hex: "#000000")
        XCTAssertNotNil(color)
        XCTAssertEqual(color?.r, 0.0)
        XCTAssertEqual(color?.g, 0.0)
        XCTAssertEqual(color?.b, 0.0)
    }

    func testParseHex_RGB_White() {
        let color = TerminalColor(hex: "#FFFFFF")
        XCTAssertNotNil(color)
        XCTAssertEqual(color?.r, 1.0)
        XCTAssertEqual(color?.g, 1.0)
        XCTAssertEqual(color?.b, 1.0)
    }

    // MARK: - Valid "#RRGGBBAA" Tests

    func testParseHex_ARGB_FullOpacity() {
        let color = TerminalColor(hex: "#FF0000FF")
        XCTAssertNotNil(color)
        XCTAssertEqual(color?.r, 1.0)
        XCTAssertEqual(color?.a, 1.0)
    }

    func testParseHex_ARGB_HalfTransparency() {
        let color = TerminalColor(hex: "#FF000080")
        XCTAssertNotNil(color)
        XCTAssertEqual(color?.r, 1.0)
        XCTAssertEqual(color?.a, 0.5019607843137255) // 128 / 255
    }

    func testParseHex_ARGB_FullyTransparent() {
        let color = TerminalColor(hex: "#00FF0000")
        XCTAssertNotNil(color)
        XCTAssertEqual(color?.r, 0.0)
        XCTAssertEqual(color?.a, 0.0)
    }

    // MARK: - Invalid Format Tests

    func testParseHex_MissingHash() {
        let color = TerminalColor(hex: "FF0000")
        XCTAssertNil(color)
    }

    func testParseHex_ShortRGB() {
        let color = TerminalColor(hex: "#FF000")
        XCTAssertNil(color)
    }

    func testParseHex_ShortARGB() {
        let color = TerminalColor(hex: "#FF0000F")
        XCTAssertNil(color)
    }

    func testParseHex_InvalidHexChars() {
        let color = TerminalColor(hex: "#GGGGGG")
        XCTAssertNil(color)
    }

    func testParseHex_EmptyString() {
        let color = TerminalColor(hex: "")
        XCTAssertNil(color)
    }

    func testParseHex_WhitespaceOnly() {
        let color = TerminalColor(hex: "   ")
        XCTAssertNil(color)
    }

    func testParseHex_LowercaseHex() {
        let color = TerminalColor(hex: "#aabbcc")
        XCTAssertNotNil(color)
        XCTAssertEqual(color?.r, 170.0 / 255.0)
        XCTAssertEqual(color?.g, 187.0 / 255.0)
        XCTAssertEqual(color?.b, 204.0 / 255.0)
    }

    // MARK: - Palette Init Tests

    func testPaletteDefaultValues() {
        let palette = TerminalColorPalette()
        XCTAssertEqual(palette.foreground.r, 1.0)
        XCTAssertEqual(palette.background.r, 0.0)
        XCTAssertEqual(palette.palette.count, 16)
        XCTAssertNil(palette.highlight)
    }

    func testPaletteFromHex() {
        let palette = TerminalColorPalette(
            foreground: "#FFFFFF",
            background: "#000000",
            cursor: "#FF0000",
            bold: "#00FF00",
            palette: nil,
            highlight: "#0000FF"
        )
        XCTAssertEqual(palette.foreground.r, 1.0)
        XCTAssertEqual(palette.background.r, 0.0)
        XCTAssertEqual(palette.cursor.r, 1.0)
        XCTAssertEqual(palette.bold.g, 1.0)
        XCTAssertEqual(palette.highlight?.b, 1.0)
    }

    func testPaletteFromHex_IgnoresInvalid() {
        let palette = TerminalColorPalette(
            foreground: "#ZZZZZZ", // invalid → falls back
            background: "#000000",
            cursor: nil,
            bold: nil,
            palette: ["#C0FFEE"],
            highlight: nil
        )
        XCTAssertFalse(palette.foreground.r == 1.0) // not white → fallback
        XCTAssertEqual(palette.background.r, 0.0)
        XCTAssertEqual(palette.palette.count, 1)
        XCTAssertEqual(palette.palette[0].r, 192.0 / 255.0)
    }
}
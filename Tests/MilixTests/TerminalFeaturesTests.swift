// Tests/MilixTests/TerminalFeaturesTests.swift
// License: MPL-2.0

import XCTest
@testable import MilixCore

final class TerminalFeaturesTests: XCTestCase {

    // MARK: - Default Feature Set

    func testSupportedFeaturesAreNonEmpty() {
        XCTAssertFalse(TerminalFeatures.supportedFeatures.isEmpty)
    }

    func testUnsupportedFeaturesDoNotOverlapSupported() {
        let overlap = TerminalFeatures.supportedFeatures.intersection(TerminalFeatures.unsupportedFeatures)
        XCTAssertTrue(overlap.isEmpty)
    }

    func testAllDefinedMinusUnsupportedEqualsSupported() {
        let calculated = TerminalFeatures.allDefined.subtracting(TerminalFeatures.unsupportedFeatures)
        XCTAssertEqual(TerminalFeatures.supportedFeatures, calculated)
    }

    // MARK: - Specific Flags

    func testBracketedPasteIsUnsupported() {
        XCTAssertTrue(TerminalFeatures.unsupportedFeatures.contains(.bracketedPaste))
    }

    func testUnicodeCaseFoldIsUnsupported() {
        XCTAssertTrue(TerminalFeatures.unsupportedFeatures.contains(.unicodeCaseFold))
    }

    func testDynamicColorModeIsUnsupported() {
        XCTAssertTrue(TerminalFeatures.unsupportedFeatures.contains(.dynamicColorMode))
    }

    func testSelectionTextIsSupported() {
        XCTAssertTrue(TerminalFeatures.supportedFeatures.contains(.selectionText))
    }

    func testBracketedPasteIsNotSupported() {
        XCTAssertFalse(TerminalFeatures.supportedFeatures.contains(.bracketedPaste))
    }

    // MARK: - All Flags Defined

    func testAllFlagsHaveUniqueRaws() {
        let allFlags: [TerminalFeatures] = [
            .eventNotification,
            .digraphs,
            .mouseHighlight,
            .pasteClipboard,
            .boldUsesPalette,
            .zoomWithDpi,
            .fontFeatures,
            .bracketedPaste,
            .cursorBlink,
            .rectCursor,
            .textPointer,
            .dynamicColorMode,
            .sgrBold,
            .boldColorMode,
            .xtermCompat,
            .localInput,
            .selectionText,
            .cursorKeys,
            .syncOutput,
            .mousePointer,
            .control8bit,
            .character9bit,
            .ansiColorLimit,
            .unicodeBidi,
            .unicodeCombining,
            .unicodeAmbiguousWidth,
            .unicodeCaseFold,
            .verticalAlignment,
        ]
        let rawValues = allFlags.map { $0.rawValue }
        XCTAssertEqual(Set(rawValues).count, rawValues.count, "All rawValues must be unique")
    }

    func testAllDefinedContainsAllFlags() {
        let expectedRaw: [UInt] = [
            1 << 0, 1 << 1, 1 << 2, 1 << 3, 1 << 4, 1 << 5, 1 << 6, 1 << 7,
            1 << 8, 1 << 9, 1 << 10, 1 << 11, 1 << 12, 1 << 13, 1 << 14, 1 << 15,
            1 << 16, 1 << 17, 1 << 18, 1 << 19, 1 << 20, 1 << 21, 1 << 22, 1 << 23,
            1 << 24, 1 << 25, 1 << 26, 1 << 27,
        ]
        for raw in expectedRaw {
            XCTAssertTrue(TerminalFeatures.allDefined.contains(TerminalFeatures(rawValue: raw)))
        }
    }

    // MARK: - Description

    func testDescriptionIncludesKnownFlags() {
        let features: TerminalFeatures = [.bracketedPaste, .cursorBlink]
        let desc = features.description
        XCTAssertTrue(desc.contains("bracketedPaste"))
        XCTAssertTrue(desc.contains("cursorBlink"))
    }

    func testDescriptionIsCommaSeparated() {
        let features: TerminalFeatures = [.bracketedPaste, .cursorBlink, .digraphs]
        let desc = features.description
        let parts = desc.components(separatedBy: ", ")
        XCTAssertEqual(parts.count, 3)
    }
}

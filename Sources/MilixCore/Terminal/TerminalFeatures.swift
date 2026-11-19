// Sources/MilixCore/Terminal/TerminalFeatures.swift
// License: MPL-2.0
//
// Flags derived from VTE's TerminalFeature enumeration.
// See: VTE source — TerminalFeature GEnum values.

import Foundation

/// Terminal feature flags mirroring VTE's `TerminalFeature` GEnum.
public struct TerminalFeatures: OptionSet, Sendable {

    public let rawValue: UInt

    public init(rawValue: UInt) {
        self.rawValue = rawValue
    }

    // MARK: - Feature Flags

    /// Event notification support.
    static let eventNotification = TerminalFeatures(rawValue: 1 << 0)

    /// Digraph input mode.
    static let digraphs = TerminalFeatures(rawValue: 1 << 1)

    /// Highlighting during paste (mouse selection tracking).
    static let mouseHighlight = TerminalFeatures(rawValue: 1 << 2)

    /// Paste to clipboard / primary selection.
    static let pasteClipboard = TerminalFeatures(rawValue: 1 << 3)

    /// Bold text uses palette colours (VTE default).
    static let boldUsesPalette = TerminalFeatures(rawValue: 1 << 4)

    /// Zoom font DPI-aware.
    static let zoomWithDpi = TerminalFeatures(rawValue: 1 << 5)

    /// OpenType font features.
    static let fontFeatures = TerminalFeatures(rawValue: 1 << 6)

    /// Bracketed paste mode.
    static let bracketedPaste = TerminalFeatures(rawValue: 1 << 7)

    /// Cursor blink mode.
    static let cursorBlink = TerminalFeatures(rawValue: 1 << 8)

    /// Rectangular / block cursor.
    static let rectCursor = TerminalFeatures(rawValue: 1 << 9)

    /// Text pointer (clickable text detection).
    static let textPointer = TerminalFeatures(rawValue: 1 << 10)

    /// Dynamic color mode (ESC [ ? 10..19).
    static let dynamicColorMode = TerminalFeatures(rawValue: 1 << 11)

    /// Bold/italic colours via ESC [ ? 10..19.
    static let sgrBold = TerminalFeatures(rawValue: 1 << 12)

    /// Bold colour mode (foreground).
    static let boldColorMode = TerminalFeatures(rawValue: 1 << 13)

    /// Xterm compatibility mode.
    static let xtermCompat = TerminalFeatures(rawValue: 1 << 14)

    /// Local input mode (process input characters).
    static let localInput = TerminalFeatures(rawValue: 1 << 15)

    /// Selection text in various formats.
    static let selectionText = TerminalFeatures(rawValue: 1 << 16)

    /// Cursor keys application mode.
    static let cursorKeys = TerminalFeatures(rawValue: 1 << 17)

    /// Synchronized output (flush mode).
    static let syncOutput = TerminalFeatures(rawValue: 1 << 18)

    /// Mouse pointer display control.
    static let mousePointer = TerminalFeatures(rawValue: 1 << 19)

    /// 8-bit control characters.
    static let control8bit = TerminalFeatures(rawValue: 1 << 20)

    /// 9-bit characters (NL/LF).
    static let character9bit = TerminalFeatures(rawValue: 1 << 21)

    /// ANSI colour limit (256-colour vs 16-colour).
    static let ansiColorLimit = TerminalFeatures(rawValue: 1 << 22)

    /// Unicode bidirectional rendering.
    static let unicodeBidi = TerminalFeatures(rawValue: 1 << 23)

    /// Unicode combining characters.
    static let unicodeCombining = TerminalFeatures(rawValue: 1 << 24)

    /// Unicode full-width / ambiguous characters.
    static let unicodeAmbiguousWidth = TerminalFeatures(rawValue: 1 << 25)

    /// Vertical alignment of terminal.
    static let verticalAlignment = TerminalFeatures(rawValue: 1 << 26)

    /// Unicode case folding (title-case).
    static let unicodeCaseFold = TerminalFeatures(rawValue: 1 << 27)

    // MARK: - All Defined Features

    /// Set of every defined feature flag.
    static var allDefined: TerminalFeatures {
        [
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
    }

    // MARK: - SwiftTerm-Incompatible Features

    /// Features that are **not** supported by SwiftTerm.
    ///
    /// - `bracketedPaste` — SwiftTerm has no bracketed paste handling.
    /// - `unicodeCaseFold` — no case-folding / title-case support.
    /// - `dynamicColorMode` — SwiftTerm cannot change colours dynamically.
    static let unsupportedFeatures: TerminalFeatures = [
        .bracketedPaste,
        .unicodeCaseFold,
        .dynamicColorMode,
    ]

    /// Set of features that **are** supported (i.e. all defined minus unsupported).
    public static var supportedFeatures: TerminalFeatures {
        allDefined.subtracting(unsupportedFeatures)
    }
}

// MARK: - String Conversion

extension TerminalFeatures {

    /// Human-readable names for known flags.
    private static var featureNames: [UInt: String] = [
        1 << 0: "eventNotification",
        1 << 1: "digraphs",
        1 << 2: "mouseHighlight",
        1 << 3: "pasteClipboard",
        1 << 4: "boldUsesPalette",
        1 << 5: "zoomWithDpi",
        1 << 6: "fontFeatures",
        1 << 7: "bracketedPaste",
        1 << 8: "cursorBlink",
        1 << 9: "rectCursor",
        1 << 10: "textPointer",
        1 << 11: "dynamicColorMode",
        1 << 12: "sgrBold",
        1 << 13: "boldColorMode",
        1 << 14: "xtermCompat",
        1 << 15: "localInput",
        1 << 16: "selectionText",
        1 << 17: "cursorKeys",
        1 << 18: "syncOutput",
        1 << 19: "mousePointer",
        1 << 20: "control8bit",
        1 << 21: "character9bit",
        1 << 22: "ansiColorLimit",
        1 << 23: "unicodeBidi",
        1 << 24: "unicodeCombining",
        1 << 25: "unicodeAmbiguousWidth",
        1 << 26: "verticalAlignment",
        1 << 27: "unicodeCaseFold",
    ]

    /// Comma-separated list of known feature names present in this set.
    public var description: String {
        var names: [String] = []
        for (bit, name) in Self.featureNames where contains(TerminalFeatures(rawValue: bit)) {
            names.append(name)
        }
        return names.joined(separator: ", ")
    }
}
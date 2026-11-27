// Sources/MilixCore/Terminal/TerminalSearchQuery.swift
// License: MPL-2.0

import Foundation

/// Direction to search for matches.
public enum SearchDirection: Sendable {
    /// Search forward (next match).
    case forward
    /// Search backward (previous match).
    case backward
}

/// Matching modes for a search query.
public struct SearchMatchMode: OptionSet, Sendable {
    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    /// Match against case.
    public static let caseSensitive = SearchMatchMode(rawValue: 1 << 0)

    /// Match whole words only.
    public static let wholeWord = SearchMatchMode(rawValue: 1 << 1)

    /// Treat the search text as a regular expression.
    public static let regularExpression = SearchMatchMode(rawValue: 1 << 2)
}

/// A search query for terminal content.
///
/// Used by `TerminalEngineProtocol.findNext(_:)` and `findPrevious(_:)`.
public struct TerminalSearchQuery: Sendable {

    /// The text to search for.
    public let text: String

    /// Matching modes: case-sensitivity, whole-word, regex.
    public let matchMode: SearchMatchMode

    /// Direction to search.
    public let direction: SearchDirection

    /// Whether to wrap around when reaching the end/beginning.
    public let wrapAround: Bool

    /// Creates a search query.
    ///
    /// - Parameters:
    ///   - text: The search string (or regex pattern when `matchMode` includes `.regularExpression`).
    ///   - matchMode: Bitwise combination of matching options. Default: no special modes.
    ///   - direction: Forward or backward. Default: `.forward`.
    ///   - wrapAround: Whether to wrap. Default: `true`.
    public init(
        text: String,
        matchMode: SearchMatchMode = [],
        direction: SearchDirection = .forward,
        wrapAround: Bool = true
    ) {
        self.text = text
        self.matchMode = matchMode
        self.direction = direction
        self.wrapAround = wrapAround
    }

    /// Convenience: case-sensitive forward search without regex.
    public static func caseSensitive(_ text: String) -> TerminalSearchQuery {
        TerminalSearchQuery(text: text, matchMode: [.caseSensitive])
    }

    /// Convenience: whole-word, case-insensitive forward search.
    public static func wholeWord(_ text: String) -> TerminalSearchQuery {
        TerminalSearchQuery(text: text, matchMode: [.wholeWord])
    }

    /// Convenience: regex forward search.
    public static func regex(_ pattern: String) -> TerminalSearchQuery {
        TerminalSearchQuery(text: pattern, matchMode: [.regularExpression])
    }
}

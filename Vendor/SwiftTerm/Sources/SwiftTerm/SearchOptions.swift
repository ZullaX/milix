import TerminalPatterns

//
//  SearchOptions.swift
//  SwiftTerm
//
//  Ported from xterm.js search addon infrastructure.
//

import Foundation

/// Options that control terminal text search behavior.
public struct SearchOptions: Equatable {
    /// Whether the search is case sensitive.
    public var caseSensitive: Bool
    /// Whether the search term should be interpreted as a regular expression.
    public var regex: Bool
    /// Whether the match must be bounded by non-word characters.
    public var wholeWord: Bool

    /// Creates a new `SearchOptions`.
    public init (caseSensitive: Bool = false, regex: Bool = false, wholeWord: Bool = false) {
        self.caseSensitive = caseSensitive
        self.regex = regex
        self.wholeWord = wholeWord
    }
}

extension SearchOptions {
    /// Uses the same compiler as terminal search.
    public static func isValidRegex(_ pattern: String, wholeWord: Bool = false) -> Bool {
        SearchOptions(regex: true, wholeWord: wholeWord).compile(pattern) != nil
    }

    func compile(_ term: String) -> TerminalPattern? {
        let expression = regex ? term : NSRegularExpression.escapedPattern(for: term)
        let pattern = wholeWord ? "\\b\(expression)\\b" : expression
        return TerminalPattern(pattern, caseSensitive: caseSensitive)
    }
}

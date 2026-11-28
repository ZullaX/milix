import CPcre2

/// The emulator searches UTF-8, as VTE does. Convert byte offsets before
/// returning a match to the terminal's character-to-cell mapping.
public final class TerminalPattern {
    private let code: OpaquePointer

    public init?(_ pattern: String, caseSensitive: Bool) {
        var flags = PCRE2_UTF | PCRE2_MULTILINE | PCRE2_NEVER_BACKSLASH_C
        if !caseSensitive { flags |= PCRE2_CASELESS }
        var error: Int32 = 0
        var offset = 0
        let bytes = pattern.utf8CString
        guard let code = bytes.withUnsafeBufferPointer({ buffer in
            buffer.baseAddress!.withMemoryRebound(to: UInt8.self, capacity: buffer.count) {
                pcre2_compile_8($0, buffer.count - 1, flags, &error, &offset, nil)
            }
        }) else { return nil }
        self.code = code
    }

    deinit { pcre2_code_free_8(code) }

    public func match(in text: String, from boundary: String.Index, reverse: Bool) -> Range<String.Index>? {
        let utf8 = text.utf8
        let limit = utf8.distance(from: utf8.startIndex, to: boundary)
        var result: Range<String.Index>?
        visitMatches(in: text, startingAt: reverse ? 0 : limit) { offsets, _ in
            if reverse && offsets[0] >= limit { return false }
            if !reverse || offsets[1] <= limit, let range = Self.range(in: text, lower: offsets[0], upper: offsets[1], expandingToCharacters: true) {
                result = range
                return reverse
            }
            return true
        }
        return result
    }

    public func captureGroups(in text: String, containingUTF16Offset offset: Int) -> [String]? {
        guard offset >= 0, offset < text.utf16.count else { return nil }
        var groups: [String]?
        visitMatches(in: text, startingAt: 0) { offsets, matchedGroups in
            guard let match = Self.range(in: text, lower: offsets[0], upper: offsets[1]) else { return true }
            let lower = text.utf16.distance(from: text.utf16.startIndex, to: match.lowerBound)
            if offset < lower { return false }
            guard offset < lower + text[match].utf16.count else { return true }
            groups = (0..<(offsets.count / 2)).map { group in
                guard group < matchedGroups else { return "" }
                return Self.range(in: text, lower: offsets[group * 2], upper: offsets[group * 2 + 1])
                    .map { String(text[$0]) } ?? ""
            }
            return false
        }
        return groups
    }

    private func visitMatches(in text: String, startingAt offset: Int,
                              visit: (UnsafeBufferPointer<Int>, Int) -> Bool) {
        let bytes = Array(text.utf8)
        guard offset < bytes.count, let data = pcre2_match_data_create_from_pattern_8(code, nil) else { return }
        defer { pcre2_match_data_free_8(data) }

        var start = offset
        while start < bytes.count {
            let matchedGroups = pcre2_match_8(code, bytes, bytes.count, start, PCRE2_NO_UTF_CHECK, data, nil)
            guard matchedGroups > 0, let offsets = pcre2_get_ovector_pointer_8(data) else { break }
            let count = Int(pcre2_get_ovector_count_8(data)) * 2
            guard visit(UnsafeBufferPointer(start: offsets, count: count), Int(matchedGroups)) else { break }
            if offsets[1] > start && offsets[0] < offsets[1] {
                start = offsets[1]
            } else {
                start = max(start, offsets[1]) + 1
                while start < bytes.count && bytes[start] & 0xC0 == 0x80 { start += 1 }
            }
        }
    }

    private static func range(in text: String, lower: Int, upper: Int,
                              expandingToCharacters: Bool = false) -> Range<String.Index>? {
        let utf8 = text.utf8
        guard lower >= 0, lower < upper, upper <= utf8.count else { return nil }
        let lowerIndex = utf8.index(utf8.startIndex, offsetBy: lower)
        let upperIndex = utf8.index(utf8.startIndex, offsetBy: upper)
        let first = String.Index(lowerIndex, within: text)
        let last = String.Index(upperIndex, within: text)
        if let first, let last { return first..<last }
        guard expandingToCharacters else { return nil }

        // Search selects terminal cells, so include the full grapheme at either edge.
        let start = first ?? text.index(before: text.index(after: lowerIndex))
        let end = last ?? text.index(after: upperIndex)
        return start..<end
    }
}

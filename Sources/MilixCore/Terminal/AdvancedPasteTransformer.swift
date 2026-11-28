import Foundation

package struct AdvancedPasteTransformer {
    package var normalizeLineEndings: Bool
    package var tabWidth: Int?
    package var stripFirstCharacter: Bool
    package var stripTrailingWhitespace: Bool

    package init(normalizeLineEndings: Bool = false, tabWidth: Int? = nil,
                 stripFirstCharacter: Bool = false, stripTrailingWhitespace: Bool = false) {
        self.normalizeLineEndings = normalizeLineEndings
        self.tabWidth = tabWidth
        self.stripFirstCharacter = stripFirstCharacter
        self.stripTrailingWhitespace = stripTrailingWhitespace
    }

    package static func plainText(_ input: String, stripPromptMarker: Bool,
                                  stripTrailingWhitespace: Bool) -> String {
        var text = input[...]
        if stripTrailingWhitespace {
            while let last = text.last, last.isWhitespace { text = text.dropLast() }
        }
        if stripPromptMarker, text.first == "#" || text.first == "$" {
            text = text.dropFirst()
        }
        return String(text)
    }

    package func transform(_ input: String) -> String {
        var result = ""
        var line = ""
        func emit(_ ending: String) {
            var content = line[...]
            if stripFirstCharacter, !content.isEmpty { content = content.dropFirst() }
            if stripTrailingWhitespace {
                while let last = content.last, last.isWhitespace { content = content.dropLast() }
            }
            if let width = tabWidth, width > 0 {
                var column = 0
                for item in content {
                    if item == "\t" {
                        let spaces = width - column % width
                        result += String(repeating: " ", count: spaces)
                        column += spaces
                    } else {
                        result.append(item)
                        column += 1
                    }
                }
            } else {
                result += content
            }
            result += ending
            line.removeAll(keepingCapacity: true)
        }
        for item in input {
            if item.isNewline { emit(normalizeLineEndings && (item == "\r" || item == "\r\n") ? "\n" : String(item)) }
            else { line.append(item) }
        }
        emit("")
        return result
    }
}

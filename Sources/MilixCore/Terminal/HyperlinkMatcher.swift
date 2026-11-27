import Foundation

package struct HyperlinkMatcher {
    package struct Match {
        package let command: String
        package let groups: [String]

        package func substitute(in template: String) -> String {
            var result = template
            let regex = try? NSRegularExpression(pattern: #"\$(\d+)"#)
            let matches = regex?.matches(in: template, range: NSRange(template.startIndex..., in: template)) ?? []
            for match in matches.reversed() {
                guard let range = Range(match.range(at: 1), in: template),
                      let index = Int(template[range]), groups.indices.contains(index),
                      let token = Range(match.range, in: result) else { continue }
                result.replaceSubrange(token, with: groups[index])
            }
            return result
        }
    }

    private struct Rule {
        let pattern: NSRegularExpression
        let command: String
    }

    private let rules: [Rule]

    package init(entries: [String]) {
        rules = entries.flatMap(Self.csv).compactMap { fields in
            guard fields.count == 3, !fields[1].isEmpty,
                  let expression = try? NSRegularExpression(
                    pattern: fields[0], options: fields[2].lowercased() == "true" ? .caseInsensitive : []) else { return nil }
            return Rule(pattern: expression, command: fields[1])
        }
    }

    package func find(in line: String, utf16Offset: Int) -> Match? {
        let span = NSRange(line.startIndex..., in: line)
        for rule in rules {
            guard let match = rule.pattern.matches(in: line, range: span).first(where: {
                NSLocationInRange(utf16Offset, $0.range)
            }) else { continue }
            let groups = (0..<match.numberOfRanges).map { index in
                Range(match.range(at: index), in: line).map { String(line[$0]) } ?? ""
            }
            return Match(command: rule.command, groups: groups)
        }
        return nil
    }

    static func csv(_ input: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var quoted = false
        var iterator = input.makeIterator()
        var next = iterator.next()
        while let character = next {
            next = iterator.next()
            if character == "\"" {
                if quoted && next == "\"" {
                    field.append(character)
                    next = iterator.next()
                } else if quoted || field.isEmpty {
                    quoted.toggle()
                } else {
                    field.append(character)
                }
            } else if !quoted && character == "," {
                row.append(field)
                field = ""
            } else if !quoted && character.isNewline {
                rows.append(row + [field])
                row = []
                field = ""
            } else {
                field.append(character)
            }
        }
        if !quoted && (!row.isEmpty || !field.isEmpty) { rows.append(row + [field]) }
        return rows
    }
}

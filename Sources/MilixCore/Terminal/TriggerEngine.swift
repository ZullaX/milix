import Foundation

package struct TriggerEngine {
    package enum Action: String {
        case updateState = "UpdateState", execute = "ExecuteCommand", notification = "SendNotification"
        case title = "UpdateTitle", bell = "PlayBell", sendText = "SendText", password = "InsertPassword"
        case badge = "UpdateBadge", runProcess = "RunProcess"
    }

    package struct Match {
        package let action: Action
        package let template: String
        let groups: [String]

        package func substitute(_ value: String) -> String {
            // Tilix exposes the complete trigger match as $-1 as well as $0.
            let template = value.replacingOccurrences(of: #"\$-1(?![0-9])"#, with: NSRegularExpression.escapedTemplate(for: "$0"),
                                                      options: .regularExpression)
            return HyperlinkMatcher.Match(command: "", groups: groups).substitute(in: template)
        }
    }

    private struct Rule {
        let regex: NSRegularExpression
        let action: Action
        let template: String
    }

    private let rules: [Rule]

    package init(entries: [String]) {
        rules = entries.flatMap(HyperlinkMatcher.csv).compactMap { fields in
            guard fields.count == 3, let action = Action(rawValue: fields[1]), !fields[0].isEmpty,
                  let regex = try? NSRegularExpression(pattern: fields[0], options: .anchorsMatchLines) else { return nil }
            return Rule(regex: regex, action: action, template: fields[2])
        }
    }

    package var isEmpty: Bool { rules.isEmpty }

    package func matches(in text: String, after previousEnd: Int) -> [Match] {
        let span = NSRange(text.startIndex..., in: text)
        var found: [(Int, Int, Match)] = []
        for (index, rule) in rules.enumerated() {
            rule.regex.enumerateMatches(in: text, range: span) { result, _, _ in
                guard let result,
                      NSMaxRange(result.range) > previousEnd || (result.range.length == 0 && result.range.location == previousEnd),
                      result.range.location < span.length else { return }
                let groups = (0..<result.numberOfRanges).map {
                    Range(result.range(at: $0), in: text).map { String(text[$0]) } ?? ""
                }
                found.append((result.range.location, index, Match(action: rule.action, template: rule.template, groups: groups)))
            }
        }
        return found.sorted { ($0.0, $0.1) < ($1.0, $1.1) }.map { $0.2 }
    }
}

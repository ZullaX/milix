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
            HyperlinkMatcher.Match(command: "", groups: groups).substitute(in: value)
        }
    }

    private struct Rule {
        let regex: NSRegularExpression
        let action: Action
        let template: String
    }

    private struct Position: Hashable {
        let rule: Int
        let offset: Int
    }

    private let rules: [Rule]
    private var history: [String] = []
    private var historyOffset = 0
    private var emitted: Set<Position> = []
    private var csi: [UInt8] = []
    private var alternateScreen = false
    private var line: [UInt8] = []
    private var escape = false
    private var control: UInt8?
    private var truncated = false

    package init(entries: [String]) {
        rules = entries.flatMap(HyperlinkMatcher.csv).compactMap { fields in
            guard fields.count == 3, let action = Action(rawValue: fields[1]), !fields[0].isEmpty,
                  let regex = try? NSRegularExpression(pattern: fields[0], options: .anchorsMatchLines) else { return nil }
            return Rule(regex: regex, action: action, template: fields[2])
        }
    }

    package var isEmpty: Bool { rules.isEmpty }

    package mutating func receive(_ data: ArraySlice<UInt8>, maximumLines: Int? = nil) -> [Match] {
        var lines: [String?] = []
        guard !rules.isEmpty else { return [] }
        for byte in data {
            if let control {
                if control == 91 {
                    if (64...126).contains(byte) {
                        if byte == 104 || byte == 108,
                           csi.first == 63,
                           csi.dropFirst().split(separator: 59).contains(where: {
                               ["47", "1047", "1049"].contains(String(decoding: $0, as: UTF8.self))
                           }) {
                            alternateScreen = byte == 104
                            lines.append(nil)
                            line.removeAll(keepingCapacity: true)
                            truncated = false
                        }
                        self.control = nil
                    } else if csi.count < 64 {
                        csi.append(byte)
                    }
                }
                else if control != 91 && (byte == 7 || (escape && byte == 92)) { self.control = nil }
                escape = byte == 27 && self.control != nil
                continue
            }
            if escape {
                if [91, 93, 80, 95, 94, 88].contains(byte) {
                    control = byte
                    csi.removeAll(keepingCapacity: true)
                }
                escape = false
                continue
            }
            if alternateScreen && byte != 27 { continue }
            switch byte {
            case 27: escape = true
            case 10:
                lines.append(truncated ? nil : String(decoding: line, as: UTF8.self))
                line.removeAll(keepingCapacity: true)
                truncated = false
            case 8: if !line.isEmpty { line.removeLast() }
            case 9, 32...255:
                if line.count < 8192 { line.append(byte) } else { truncated = true }
            default: break
            }
        }
        let limit = maximumLines.map { max(0, $0) } ?? Int.max
        var results: [Match] = []
        var remaining = limit
        let recent = lines.reversed().prefix {
            if $0 == nil { return true }
            guard remaining > 0 else { return false }
            remaining -= 1
            return true
        }
        let skipped = lines.count - recent.count
        if skipped > 0 { clearHistory() }
        var batch: [String] = []
        for line in lines.dropFirst(skipped) {
            if let line {
                batch.append(line)
            } else {
                results.append(contentsOf: append(batch, limit: limit))
                batch.removeAll(keepingCapacity: true)
                clearHistory()
            }
        }
        results.append(contentsOf: append(batch, limit: limit))
        return results
    }

    package var hasPendingLine: Bool {
        !alternateScreen && !truncated && !line.isEmpty && !escape && control == nil
    }

    package mutating func flushPendingLine(maximumLines: Int? = nil) -> [Match] {
        let limit = maximumLines ?? Int.max
        guard limit > 0, hasPendingLine, let pending = String(bytes: line, encoding: .utf8) else { return [] }
        let older = max(0, history.count - (limit - 1))
        let prefix = history.dropFirst(older)
        let previousEnd = prefix.reduce(0) { $0 + $1.utf16.count + 1 }
        let offset = historyOffset + history.prefix(older).reduce(0) { $0 + $1.utf16.count + 1 }
        let text = prefix.isEmpty ? pending : prefix.joined(separator: "\n") + "\n" + pending
        return matches(in: text, previousEnd: previousEnd, offset: offset)
    }

    private mutating func clearHistory() {
        history.removeAll(keepingCapacity: true)
        historyOffset = 0
        emitted.removeAll(keepingCapacity: true)
    }

    private mutating func append(_ batch: [String], limit: Int) -> [Match] {
        guard !batch.isEmpty else { return [] }
        discardHistory(max(0, history.count - (limit - batch.count)))
        let previousEnd = history.reduce(0) { $0 + $1.utf16.count + 1 }
        history.append(contentsOf: batch)
        let text = history.joined(separator: "\n") + "\n"
        let matches = matches(in: text, previousEnd: previousEnd, offset: historyOffset)
        var retainedBytes = 0
        let retained = history.reversed().prefix {
            retainedBytes += $0.utf8.count + 1
            return retainedBytes <= 256 * 1024
        }.count
        discardHistory(history.count - min(retained, 256))
        return matches
    }

    private mutating func matches(in text: String, previousEnd: Int, offset: Int) -> [Match] {
        let span = NSRange(text.startIndex..., in: text)
        var found: [(Int, Int, Match)] = []
        var positions = emitted
        for (index, rule) in rules.enumerated() {
            var count = 0
            rule.regex.enumerateMatches(in: text, range: span) { result, _, stop in
                guard let result,
                      NSMaxRange(result.range) > previousEnd || (result.range.length == 0 && result.range.location == previousEnd),
                      result.range.location < span.length else { return }
                let position = Position(rule: index, offset: offset + result.range.location)
                guard positions.insert(position).inserted else { return }
                let groups = (0..<result.numberOfRanges).map {
                    Range(result.range(at: $0), in: text).map { String(text[$0]) } ?? ""
                }
                found.append((result.range.location, index, Match(action: rule.action, template: rule.template, groups: groups)))
                count += 1
                if count >= 100 { stop.pointee = true }
            }
        }
        emitted = positions
        return found.sorted { ($0.0, $0.1) < ($1.0, $1.1) }.map { $0.2 }
    }

    private mutating func discardHistory(_ count: Int) {
        guard count > 0 else { return }
        historyOffset += history.prefix(count).reduce(0) { $0 + $1.utf16.count + 1 }
        history.removeFirst(count)
        emitted = emitted.filter { $0.offset >= historyOffset }
    }
}

import AppKit
import MilixCore

enum HyperlinkCoordinator {
    static func open(_ link: String) -> Bool {
        guard let url = URL(string: link), let scheme = url.scheme?.lowercased(),
              ["http", "https", "ftp", "mailto", "file", "ssh", "telnet"].contains(scheme) else { return false }
        if url.isFileURL, let host = url.host, !host.isEmpty, host != "localhost", host != LocalHost.name {
            return false
        }
        return NSWorkspace.shared.open(url)
    }

    static func openLocalPath(in line: String, offset: Int) -> Bool {
        let span = NSRange(line.startIndex..., in: line)
        let regex = try? NSRegularExpression(pattern: #"(?<![\w:/])(?:/[^\s<>:"'|]+)+"#)
        guard let result = regex?.matches(in: line, range: span).first(where: { NSLocationInRange(offset, $0.range) }),
              let range = Range(result.range, in: line) else { return false }
        let path = String(line[range]).trimmingCharacters(in: CharacterSet(charactersIn: ".,;)"))
        guard FileManager.default.fileExists(atPath: path) else { return false }
        return NSWorkspace.shared.open(URL(fileURLWithPath: path))
    }

    static func run(_ match: HyperlinkMatcher.Match, in window: NSWindow, directory: String?, variables: [String: String]) {
        guard window.attachedSheet == nil else { return }
        do {
            let arguments = try TerminalCommand.split(TitleFormatter.expand(match.command, values: variables))
                .map { match.substitute(in: $0) }
            let command = try TerminalCommand.resolve(arguments.map(Bookmark.quote).joined(separator: " "),
                                                       environment: ProcessInfo.processInfo.environment, directory: directory)
            let alert = NSAlert()
            alert.messageText = UIStrings.text("Open Custom Hyperlink?")
            alert.informativeText = command.map(Bookmark.quote).joined(separator: " ")
            alert.addButton(withTitle: UIStrings.text("Cancel"))
            alert.addButton(withTitle: UIStrings.text("Run"))
            alert.beginSheetModal(for: window) { response in
                guard response == .alertSecondButtonReturn, let executable = command.first else { return }
                let process = Process()
                process.executableURL = URL(fileURLWithPath: executable)
                process.arguments = Array(command.dropFirst())
                if let directory { process.currentDirectoryURL = URL(fileURLWithPath: directory, isDirectory: true) }
                do { try process.run() }
                catch { DispatchQueue.main.async { NSAlert(error: error).beginSheetModal(for: window) } }
            }
        } catch { NSAlert(error: error).beginSheetModal(for: window) }
    }
}

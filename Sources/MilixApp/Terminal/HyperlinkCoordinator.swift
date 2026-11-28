import AppKit
import Darwin
import MilixCore

enum HyperlinkCoordinator {
    private static let additionalSchemes = [
        "ftps", "sftp", "webcal", "nntp", "news", "man", "info", "sip", "sips", "h323"
    ]

    private static let supplementalAddress: NSRegularExpression = {
        let domain = #"(?:[\w-]+\.)+[\w-]+|\[[a-f0-9:.]+\]"#
        let email = #"[\w%+-]+(?:\.[\w%+-]+)*@(?:"# + domain + ")"
        let web = #"(?:www|ftp)\.(?:[\w-]+\.)*[\w-]+(?::[0-9]+)?(?![\w@-]|\.[\w.-])(?:[/?#][^\s<>"'\[\]()]*)?"#
        let payload = #"(?:[^\s<>"'()]|\([^\s<>"'()]+\))+"#
        let explicit = "(?:" + additionalSchemes.joined(separator: "|") + "):" + payload
        return try! NSRegularExpression(pattern: #"(?<![\w@./:+-])(?:("# + email + ")|(" + explicit + ")|" + web + ")",
                                        options: .caseInsensitive)
    }()

    static func supplementalLink(in line: String, offset: Int) -> (address: String, url: String)? {
        let span = NSRange(line.startIndex..., in: line)
        for match in supplementalAddress.matches(in: line, range: span) where NSLocationInRange(offset, match.range) {
            guard let range = Range(match.range, in: line) else { continue }
            let address = String(line[range]).trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!?"))
            guard offset < match.range.location + address.utf16.count else { continue }
            if match.range(at: 2).location != NSNotFound { return (address, address) }
            if match.range(at: 1).location != NSNotFound {
                if address.hasSuffix("]"), let bracket = address.lastIndex(of: "[") {
                    let host = String(address[address.index(after: bracket)..<address.index(before: address.endIndex)])
                    var ipv4 = in_addr()
                    var ipv6 = in6_addr()
                    guard inet_pton(AF_INET, host, &ipv4) == 1 || inet_pton(AF_INET6, host, &ipv6) == 1 else { continue }
                }
                return (address, "mailto:" + address)
            }
            return (address, "http://" + address)
        }
        return nil
    }

    static func open(_ link: String, in window: NSWindow? = nil,
                     openURL: (URL) -> Bool = { NSWorkspace.shared.open($0) }) -> Bool {
        guard let url = URL(string: link), let scheme = url.scheme?.lowercased(),
              (["http", "https", "ftp", "mailto", "file", "ssh", "telnet"] + additionalSchemes).contains(scheme) else { return false }
        guard url.isFileURL else { return openURL(url) }
        guard var local = URLComponents(url: url, resolvingAgainstBaseURL: false),
              local.percentEncodedPath.hasPrefix("/"), !local.percentEncodedPath.hasPrefix("//") else { return false }
        let host = local.host?.lowercased() ?? ""
        guard host.isEmpty || host == "localhost" || host == LocalHost.name.lowercased() else {
            if let window, window.attachedSheet == nil {
                let alert = NSAlert()
                alert.messageText = UIStrings.text("Remote File URI Unsupported")
                alert.informativeText = UIStrings.text("File links can only open files stored on this Mac.") + "\n\n" + link
                alert.addButton(withTitle: UIStrings.text("OK"))
                alert.beginSheetModal(for: window)
            }
            return false
        }
        local.host = ""
        guard let localURL = local.url else { return false }
        return openURL(localURL)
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

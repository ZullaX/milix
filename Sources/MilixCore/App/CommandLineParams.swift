import Foundation

package struct CommandLineParams: Codable, Equatable {
    package struct Geometry: Codable, Equatable {
        package let columns: Int
        package let rows: Int
        package let x: Int?
        package let y: Int?
        private let negativeX: Bool?
        private let negativeY: Bool?

        package var alignsRight: Bool { negativeX ?? ((x ?? 0) < 0) }
        package var alignsBottom: Bool { negativeY ?? ((y ?? 0) < 0) }

        init(_ value: String) throws {
            let regex = try NSRegularExpression(pattern: #"^(\d+)x(\d+)(?:([+-]\d+)([+-]\d+))?$"#)
            guard let match = regex.firstMatch(in: value, range: NSRange(value.startIndex..., in: value)) else {
                throw Invalid.argument(value)
            }
            func component(_ index: Int) -> Substring? {
                Range(match.range(at: index), in: value).map { value[$0] }
            }
            func number(_ index: Int) -> Int? { component(index).flatMap { Int($0) } }
            guard let columns = number(1), let rows = number(2), (1...1000).contains(columns), (1...1000).contains(rows),
                  match.range(at: 3).location == NSNotFound || (number(3) != nil && number(4) != nil) else {
                throw Invalid.argument(value)
            }
            self.columns = columns
            self.rows = rows
            x = number(3)
            y = number(4)
            negativeX = component(3).map { $0.hasPrefix("-") }
            negativeY = component(4).map { $0.hasPrefix("-") }
        }
    }

    package enum Invalid: LocalizedError {
        case option(String), missing(String), argument(String)
        case incompatibility(String, status: Int32 = 2)

        package var exitStatus: Int32 {
            if case let .incompatibility(_, status) = self { return status }
            return 2
        }
        public var errorDescription: String? {
            switch self {
            case let .option(option): return "Unknown option: \(option)"
            case let .missing(option): return "Missing value for \(option)"
            case let .argument(value): return "Invalid argument: \(value)"
            case let .incompatibility(message, _): return message
            }
        }
    }

    package var invocationDirectory: String?
    package var workingDirectory: String?
    package var profile: String?
    package var title: String?
    package var sessionFiles: [String] = []
    package var command: String?
    package var action: String?
    package var terminalUUID: String?
    package var group: String?
    package var windowStyle: String?
    package var geometry: Geometry?
    package var quake = false
    package var maximize = false
    package var minimize = false
    package var fullscreen = false
    package var focusWindow = false
    package var newProcess = false
    package var preferences = false
    package var help = false
    package var version = false

    package init() {}

    package init(arguments: [String], directory: String = FileManager.default.currentDirectoryPath) throws {
        self.init()
        var iterator = arguments.makeIterator()
        func absolute(_ path: String) -> String {
            let expanded = (path as NSString).expandingTildeInPath
            if expanded.hasPrefix("/") { return URL(fileURLWithPath: expanded).standardizedFileURL.path }
            return URL(fileURLWithPath: directory, isDirectory: true).appendingPathComponent(expanded).standardizedFileURL.path
        }
        while let argument = iterator.next() {
            if argument.hasPrefix("-psn_") { continue }
            let parts = argument.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            let option = String(parts[0])
            func value() throws -> String {
                guard let result = parts.count == 2 ? String(parts[1]) : iterator.next(), !result.isEmpty else {
                    throw Invalid.missing(option)
                }
                return result
            }
            switch option {
            case "-w", "--working-directory": workingDirectory = absolute(try value())
            case "-p", "--profile": profile = try value()
            case "-t", "--title": title = try value()
            case "-s", "--session": sessionFiles.append(absolute(try value()))
            case "-e" where parts.count == 1:
                let first = try value()
                var argv = [first]
                while let item = iterator.next() { argv.append(item) }
                command = argv.count == 1 ? first : Self.quotedCommand(argv)
            case "-e", "--command": command = try value()
            case "-a", "--action": action = try value()
            case "-g", "--group": group = try value()
            case "--terminal-uuid", "--terminalUUID": terminalUUID = try value()
            case "--window-style":
                let style = try value()
                guard ["normal", "disable-csd", "disable-csd-hide-toolbar", "borderless"].contains(style) else {
                    throw Invalid.argument(style)
                }
                windowStyle = style
            case "--geometry": geometry = try Geometry(value())
            case "-x", "--execute":
                var argv = parts.count == 2 ? [String(parts[1])] : []
                while let item = iterator.next() { argv.append(item) }
                guard !argv.isEmpty else { throw Invalid.missing(option) }
                command = Self.quotedCommand(argv)
            default:
                guard parts.count == 1 else { throw Invalid.option(argument) }
                switch option {
                case "-q", "--quake": quake = true
                case "--maximize": maximize = true
                case "--minimize": minimize = true
                case "--full-screen": fullscreen = true
                case "--focus-window": focusWindow = true
                case "--new-process": newProcess = true
                case "--preferences": preferences = true
                case "-h", "--help": help = true
                case "-v", "--version": version = true
                default: throw Invalid.option(option)
                }
            }
        }
        if action != nil { invocationDirectory = directory }
        if !sessionFiles.isEmpty && (profile != nil || workingDirectory != nil || command != nil) {
            throw Invalid.incompatibility("Session files cannot be combined with a profile, directory, or command.", status: 1)
        }
        if quake && (maximize || minimize || geometry != nil) {
            throw Invalid.incompatibility("Quake mode cannot be combined with maximize, minimize, or geometry.", status: 3)
        }
        if let group, group.utf8.count > 64 { throw Invalid.argument(group) }
    }

    private static func quotedCommand(_ argv: [String]) -> String {
        argv.map { "'" + $0.replacingOccurrences(of: "'", with: "'\\''") + "'" }.joined(separator: " ")
    }

    package static let usage = """
    Usage: Milix [options]
      -w, --working-directory DIRECTORY
      -p, --profile PROFILE
      -t, --title TITLE
      -s, --session FILE
      -e, --command COMMAND
      -x, --execute EXECUTABLE [ARGUMENTS...]
      -a, --action ACTION
          --terminal-uuid UUID
      -q, --quake
      -g, --group NAME
          --maximize
          --minimize
          --full-screen
          --focus-window
          --window-style STYLE
          --geometry COLSxROWS[+X+Y]
          --new-process
          --preferences
      -v, --version
      -h, --help
    """
}

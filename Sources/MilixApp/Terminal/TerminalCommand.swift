import Foundation

enum TerminalCommand {
    enum Invalid: LocalizedError {
        case arguments, executable(String)

        var errorDescription: String? {
            switch self {
            case .arguments: return "The terminal command is empty or contains an unfinished quote or escape."
            case let .executable(name): return "The terminal command is not executable: \(name)"
            }
        }
    }

    static func resolve(_ command: String, environment: [String: String], directory: String?) throws -> [String] {
        var arguments = try split(command)
        guard let executable = arguments.first, !executable.isEmpty else { throw Invalid.arguments }
        let base = URL(fileURLWithPath: directory ?? FileManager.default.homeDirectoryForCurrentUser.path, isDirectory: true)
        let candidates: [String]
        if executable.hasPrefix("/") {
            candidates = [executable]
        } else if executable.contains("/") {
            candidates = [base.appendingPathComponent(executable).path]
        } else {
            candidates = (environment["PATH"] ?? "/usr/bin:/bin").components(separatedBy: ":").map {
                let folder = $0.hasPrefix("/") ? URL(fileURLWithPath: $0) : base.appendingPathComponent($0)
                return folder.appendingPathComponent(executable).path
            }
        }
        guard let path = candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else {
            throw Invalid.executable(executable)
        }
        arguments[0] = path
        return arguments
    }

    static func split(_ command: String) throws -> [String] {
        var arguments: [String] = []
        var argument = ""
        var quote: Character?
        var escaped = false
        var started = false
        for character in command {
            if escaped {
                if quote == "\"", !["\"", "\\", "$", "`", "\n"].contains(character) { argument.append("\\") }
                if character != "\n" {
                    argument.append(character)
                    started = true
                }
                escaped = false
            } else if character == "\\", quote != "'" {
                escaped = true
            } else if let enclosing = quote {
                if character == enclosing { quote = nil } else { argument.append(character) }
            } else if character == "'" || character == "\"" {
                quote = character
                started = true
            } else if character.isWhitespace {
                if started { arguments.append(argument) }
                argument = ""
                started = false
            } else if character == "#", !started {
                break
            } else {
                argument.append(character)
                started = true
            }
        }
        guard quote == nil, !escaped else { throw Invalid.arguments }
        if started { arguments.append(argument) }
        return arguments
    }
}

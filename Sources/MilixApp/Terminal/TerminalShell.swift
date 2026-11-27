import Darwin
import Foundation

enum TerminalShell {
    static var availablePaths: [String] {
        let contents = (try? String(contentsOfFile: "/etc/shells", encoding: .utf8)) ?? ""
        let configured = contents.split(whereSeparator: \.isNewline).compactMap {
            $0.split(whereSeparator: \.isWhitespace).first.map(String.init)
        }
        let paths = configured + [systemPath(environment: ProcessInfo.processInfo.environment)]
        return Array(Set(paths.filter(isExecutableShell))).sorted()
    }

    static func command(path: String?, login: Bool, environment: [String: String]) throws -> [String] {
        if let path, !isExecutableShell(path) { throw TerminalCommand.Invalid.executable(path) }
        return [path ?? systemPath(environment: environment)] + (login ? ["-l"] : [])
    }

    private static func systemPath(environment: [String: String]) -> String {
        // Launch Services may omit SHELL. Read the login account without doing a hostname lookup.
        let configuredBufferSize = sysconf(_SC_GETPW_R_SIZE_MAX)
        var record = passwd()
        var result: UnsafeMutablePointer<passwd>?
        var buffer = [CChar](repeating: 0, count: configuredBufferSize > 0 ? configuredBufferSize : 16_384)
        let accountShell = buffer.withUnsafeMutableBufferPointer { characters -> String? in
            guard getpwuid_r(getuid(), &record, characters.baseAddress, characters.count, &result) == 0,
                  result != nil, let shell = record.pw_shell else { return nil }
            return String(cString: shell)
        }
        return [accountShell, environment["SHELL"], "/bin/zsh", "/bin/sh"].compactMap { $0 }
            .first(where: isExecutableShell) ?? "/bin/sh"
    }

    private static func isExecutableShell(_ path: String) -> Bool {
        guard path.hasPrefix("/") else { return false }
        var directory: ObjCBool = false
        let manager = FileManager.default
        return manager.fileExists(atPath: path, isDirectory: &directory)
            && !directory.boolValue && manager.isExecutableFile(atPath: path)
    }
}

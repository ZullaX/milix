import Darwin
import Foundation

enum TerminalShell {
    private static let executableNames: Set<String> = [
        "bash", "csh", "dash", "elvish", "fish", "ksh", "mksh", "nu", "osh", "pwsh",
        "sh", "tcsh", "xonsh", "yash", "ysh", "zsh"
    ]

    static var availablePaths: [String] {
        let contents = (try? String(contentsOfFile: "/etc/shells", encoding: .utf8)) ?? ""
        let environment = ProcessInfo.processInfo.environment
        let home = FileManager.default.homeDirectoryForCurrentUser
        // Apps launched from Finder may receive only the system PATH.
        let additionalDirectories = [
            "/bin", "/opt/homebrew/bin", "/usr/local/bin", "/opt/local/bin",
            home.appendingPathComponent(".local/bin").path,
            home.appendingPathComponent(".nix-profile/bin").path
        ]
        return installedPaths(registeredShells: contents, systemShell: systemPath(environment: environment),
                              environment: environment, additionalDirectories: additionalDirectories)
    }

    static func installedPaths(registeredShells: String, systemShell: String,
                               environment: [String: String], additionalDirectories: [String]) -> [String] {
        let configured = registeredShells.split(whereSeparator: \.isNewline).compactMap {
            $0.split(whereSeparator: \.isWhitespace).first.map(String.init)
        }
        let pathDirectories = (environment["PATH"] ?? "").split(separator: ":").map(String.init)
        let directories = Set((pathDirectories + additionalDirectories).filter { $0.hasPrefix("/") })
        let discovered = directories.flatMap { directory in
            executableNames.map { URL(fileURLWithPath: directory, isDirectory: true).appendingPathComponent($0).path }
        }
        let paths = configured + [systemShell] + [environment["SHELL"]].compactMap { $0 } + discovered
        return Array(Set(paths.filter(isExecutableShell))).sorted()
    }

    static func isKnownExecutableName(_ name: String) -> Bool { executableNames.contains(name) }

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

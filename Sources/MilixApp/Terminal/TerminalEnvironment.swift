import Darwin
import Foundation

enum TerminalEnvironment {
    static let variables: [String: String] = {
        var environment = ProcessInfo.processInfo.environment
        let shell = TerminalShell.systemPath(environment: environment)
        if let path = loginPath(shell: shell, environment: environment) {
            environment["PATH"] = path
        }
        return environment
    }()

    static func loginPath(shell: String, environment: [String: String], timeout: TimeInterval = 1) -> String? {
        let manager = FileManager.default
        let folder = manager.temporaryDirectory.appendingPathComponent("Milix-path-" + UUID().uuidString)
        do {
            try manager.createDirectory(at: folder, withIntermediateDirectories: false,
                                        attributes: [.posixPermissions: 0o700])
        } catch {
            return nil
        }
        defer { try? manager.removeItem(at: folder) }

        // A startup file can print banners or leave a background process holding stdout.
        // Capture to a file with a unique delimiter so neither can block the read.
        let output = folder.appendingPathComponent("stdout")
        guard manager.createFile(atPath: output.path, contents: nil),
              let writer = try? FileHandle(forWritingTo: output) else { return nil }
        defer { try? writer.close() }

        let delimiter = "MILIX_PATH_" + UUID().uuidString
        let process = Process()
        process.executableURL = URL(fileURLWithPath: shell)
        process.arguments = ["-l", "-i", "-c", "printf '%s%s%s' '\(delimiter)' \"$PATH\" '\(delimiter)'"]
        process.currentDirectoryURL = manager.homeDirectoryForCurrentUser
        var startupEnvironment = environment
        startupEnvironment["SHELL_SESSIONS_DISABLE"] = "1"
        process.environment = startupEnvironment
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = writer
        process.standardError = FileHandle.nullDevice

        let completed = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in completed.signal() }
        do {
            try process.run()
        } catch {
            return nil
        }
        guard completed.wait(timeout: .now() + timeout) == .success else {
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
            return nil
        }
        guard process.terminationStatus == 0, let reader = try? FileHandle(forReadingFrom: output) else { return nil }
        defer { try? reader.close() }
        do {
            let end = try reader.seekToEnd()
            try reader.seek(toOffset: end > 65_536 ? end - 65_536 : 0)
            let data = try reader.read(upToCount: 65_536) ?? Data()
            let parts = String(decoding: data, as: UTF8.self).components(separatedBy: delimiter)
            guard parts.count >= 3 else { return nil }
            let path = parts[parts.count - 2]
            return path.isEmpty ? nil : path
        } catch {
            return nil
        }
    }
}

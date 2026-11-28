import Darwin
import Foundation

package final class SingleInstanceCoordinator {
    private let folder: URL
    private let file: Int32

    package init(namespace: String, group: String?, baseDirectory: URL? = nil) throws {
        let home = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                               appropriateFor: nil, create: true)
        let key = (group ?? "").utf8.map { String(format: "%02x", $0) }.joined()
        folder = (baseDirectory ?? home).appendingPathComponent(namespace, isDirectory: true)
            .appendingPathComponent("instances-" + key, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        file = open(folder.appendingPathComponent("lock").path, O_CREAT | O_RDWR | O_CLOEXEC | O_NOFOLLOW, 0o600)
        guard file >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
    }

    deinit { close(file) }

    package func claimPrimary() throws -> Bool {
        if flock(file, LOCK_EX | LOCK_NB) == 0 { return true }
        if errno == EWOULDBLOCK { return false }
        throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }

    package struct Reply: Codable, Equatable {
        package let status: Int32
        package let diagnostic: String?

        package init(status: Int32 = 0, diagnostic: String? = nil) {
            self.status = status
            self.diagnostic = diagnostic
        }
    }

    private func requestURL() -> URL {
        let id = String(format: "%020llu", DispatchTime.now().uptimeNanoseconds) + "-" + UUID().uuidString
        return folder.appendingPathComponent(id).appendingPathExtension("json")
    }

    private func replyFolder(for request: URL) -> URL {
        folder.appendingPathComponent("." + request.deletingPathExtension().lastPathComponent + ".reply", isDirectory: true)
    }

    package func forward(_ params: CommandLineParams) throws {
        try JSONEncoder().encode(params).write(to: requestURL(), options: .atomic)
    }

    package func forwardAndWait(_ params: CommandLineParams, timeout: TimeInterval = 10) throws -> Reply {
        let request = requestURL()
        let replies = replyFolder(for: request)
        let response = replies.appendingPathComponent("result")
        let manager = FileManager.default
        try manager.createDirectory(at: replies, withIntermediateDirectories: false,
                                    attributes: [.posixPermissions: 0o700])
        defer {
            try? manager.removeItem(at: request)
            try? manager.removeItem(at: replies)
        }
        try JSONEncoder().encode(params).write(to: request, options: .atomic)
        let deadline = ProcessInfo.processInfo.systemUptime + timeout
        repeat {
            if let data = try? Data(contentsOf: response) {
                return try JSONDecoder().decode(Reply.self, from: data)
            }
            if try claimPrimary() {
                flock(file, LOCK_UN)
                if let data = try? Data(contentsOf: response) {
                    return try JSONDecoder().decode(Reply.self, from: data)
                }
                return Reply(status: 1, diagnostic: "The running Milix instance exited before replying.")
            }
            Thread.sleep(forTimeInterval: 0.02)
        } while ProcessInfo.processInfo.systemUptime < deadline
        return Reply(status: 1, diagnostic: "Timed out waiting for the running Milix instance.")
    }

    package func processPendingRequests(_ handle: (CommandLineParams) -> Reply) {
        let paths = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isRegularFileKey],
                                                                  options: .skipsHiddenFiles)) ?? []
        for path in paths.filter({ $0.pathExtension == "json" }).sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            guard let info = try? path.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                  info.isRegularFile == true, let size = info.fileSize, size < 1_000_000,
                  let data = try? Data(contentsOf: path),
                  let params = try? JSONDecoder().decode(CommandLineParams.self, from: data) else {
                try? FileManager.default.removeItem(at: path)
                continue
            }
            do { try FileManager.default.removeItem(at: path) } catch { continue }
            let reply = handle(params)
            let replies = replyFolder(for: path)
            guard FileManager.default.fileExists(atPath: replies.path) else { continue }
            try? JSONEncoder().encode(reply).write(to: replies.appendingPathComponent("result"), options: .atomic)
        }
    }
}

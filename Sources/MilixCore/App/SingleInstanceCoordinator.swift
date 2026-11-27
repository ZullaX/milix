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

    package func forward(_ params: CommandLineParams) throws {
        let id = String(format: "%020llu", DispatchTime.now().uptimeNanoseconds) + "-" + UUID().uuidString
        try JSONEncoder().encode(params).write(to: folder.appendingPathComponent(id).appendingPathExtension("json"), options: .atomic)
    }

    package func pendingRequests() -> [CommandLineParams] {
        let paths = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isRegularFileKey],
                                                                  options: .skipsHiddenFiles)) ?? []
        return paths.filter { $0.pathExtension == "json" }.sorted { $0.lastPathComponent < $1.lastPathComponent }.compactMap { path in
            defer { try? FileManager.default.removeItem(at: path) }
            guard let info = try? path.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                  info.isRegularFile == true, let size = info.fileSize, size < 1_000_000,
                  let data = try? Data(contentsOf: path) else { return nil }
            return try? JSONDecoder().decode(CommandLineParams.self, from: data)
        }
    }
}

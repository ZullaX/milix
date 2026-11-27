import AppKit
import Darwin

enum InstallerCleanup {
    private static let identifierKey = "MilixInstallerID"

    struct MountedImage: Equatable {
        let mount: URL
        let image: URL
    }

    private struct FileIdentity: Equatable {
        let device: dev_t
        let inode: ino_t
    }

    static func offer(for bundle: Bundle = .main, in window: NSWindow) {
        guard let id = (bundle.object(forInfoDictionaryKey: identifierKey) as? String).flatMap(UUID.init(uuidString:)),
              isInstalled(bundle.bundleURL) else { return }
        let preference = "installer-cleanup-\(id.uuidString)"
        guard !UserDefaults.standard.bool(forKey: preference) else { return }

        DispatchQueue.global(qos: .utility).async { [weak window] in
            guard let candidate = mountedImage(for: id) else { return }
            DispatchQueue.main.async {
                guard let window, window.isVisible, window.attachedSheet == nil,
                      !UserDefaults.standard.bool(forKey: preference) else { return }
                UserDefaults.standard.set(true, forKey: preference)
                let alert = NSAlert()
                alert.messageText = UIStrings.text("Milix is installed")
                alert.informativeText = String(format: UIStrings.text("Eject and move “%@” to the Trash?"),
                                               candidate.image.lastPathComponent)
                alert.addButton(withTitle: UIStrings.text("Move to Trash"))
                alert.addButton(withTitle: UIStrings.text("Keep Disk Image"))
                alert.beginSheetModal(for: window) { response in
                    guard response == .alertFirstButtonReturn else { return }
                    DispatchQueue.global(qos: .utility).async {
                        do { try remove(candidate, matching: id) }
                        catch {
                            DispatchQueue.main.async {
                                guard window.isVisible, window.attachedSheet == nil else { return }
                                let failure = NSAlert()
                                failure.messageText = UIStrings.text("Could not remove the Milix installer")
                                failure.informativeText = error.localizedDescription
                                failure.beginSheetModal(for: window)
                            }
                        }
                    }
                }
            }
        }
    }

    static func isInstalled(_ url: URL, home: URL = FileManager.default.homeDirectoryForCurrentUser) -> Bool {
        let parent = url.resolvingSymlinksInPath().deletingLastPathComponent().path
        let applications = URL(fileURLWithPath: "/Applications", isDirectory: true).resolvingSymlinksInPath().path
        let userApplications = home.appendingPathComponent("Applications", isDirectory: true).resolvingSymlinksInPath().path
        return parent == applications || parent == userApplications
    }

    static func match(in data: Data, identifier: UUID, volumes: String = "/Volumes") -> MountedImage? {
        guard let root = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let images = root["images"] as? [[String: Any]] else { return nil }
        var matches: [MountedImage] = []
        for image in images {
            guard image["writeable"] as? Bool == false,
                  let path = image["image-path"] as? String, path.hasPrefix("/"),
                  let entities = image["system-entities"] as? [[String: Any]] else { continue }
            let file = URL(fileURLWithPath: path)
            guard file.pathExtension.lowercased() == "dmg" else { continue }
            for entity in entities {
                guard let mountPath = entity["mount-point"] as? String, mountPath.hasPrefix(volumes + "/"),
                      let bundle = Bundle(url: URL(fileURLWithPath: mountPath).appendingPathComponent("Milix.app")),
                      bundle.bundleIdentifier == "io.github.milix.Milix",
                      let installedID = bundle.object(forInfoDictionaryKey: identifierKey) as? String,
                      UUID(uuidString: installedID) == identifier, fileIdentity(file) != nil else { continue }
                matches.append(MountedImage(mount: URL(fileURLWithPath: mountPath), image: file))
            }
        }
        return matches.count == 1 ? matches.first : nil
    }

    private static func mountedImage(for identifier: UUID) -> MountedImage? {
        guard let output = try? hdiutil(["info", "-plist"]) else { return nil }
        return match(in: output, identifier: identifier)
    }

    private static func fileIdentity(_ url: URL) -> FileIdentity? {
        var attributes = stat()
        guard lstat(url.path, &attributes) == 0,
              attributes.st_mode & S_IFMT == S_IFREG else { return nil }
        return FileIdentity(device: attributes.st_dev, inode: attributes.st_ino)
    }

    private static func remove(_ candidate: MountedImage, matching id: UUID) throws {
        guard mountedImage(for: id) == candidate, let identity = fileIdentity(candidate.image) else {
            throw CocoaError(.fileNoSuchFile)
        }
        _ = try hdiutil(["detach", candidate.mount.path])
        guard fileIdentity(candidate.image) == identity else { throw CocoaError(.fileNoSuchFile) }
        try FileManager.default.trashItem(at: candidate.image, resultingItemURL: nil)
    }

    private static func hdiutil(_ arguments: [String]) throws -> Data {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
        process.arguments = arguments
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        try process.run()
        let output = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw CocoaError(.fileWriteUnknown)
        }
        return output
    }
}

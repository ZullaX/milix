import AppKit

final class FinderDirectoryService: NSObject {
    private let openDirectories: ([URL]) -> Void

    init(openDirectories: @escaping ([URL]) -> Void) {
        self.openDirectories = openDirectories
    }

    @objc(openDirectories:userData:error:)
    func open(_ pasteboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString?>?) {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
        let urls = (pasteboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL]) ?? []
        var seen = Set<URL>()
        let directories = urls.map(\.standardizedFileURL).filter { url in
            var directory: ObjCBool = false
            return url.isFileURL && FileManager.default.fileExists(atPath: url.path, isDirectory: &directory)
                && directory.boolValue && seen.insert(url).inserted
        }
        guard !directories.isEmpty else {
            error?.pointee = UIStrings.text("Select a folder to open in Milix.") as NSString
            return
        }
        openDirectories(directories)
    }
}

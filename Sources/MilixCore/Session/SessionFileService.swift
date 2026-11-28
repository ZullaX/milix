import Foundation

package struct SessionFileService {
    private let settings: AppSettings
    private let recentLimit = 12

    package init(settings: AppSettings) { self.settings = settings }

    package var recentFiles: [URL] {
        settings.recentSessionFiles.map { URL(fileURLWithPath: $0) }
    }

    package func load(from url: URL) throws -> SessionDocument {
        try SessionSerializer.decode(Data(contentsOf: url))
    }

    package func save(_ document: SessionDocument, to url: URL) throws {
        try SessionSerializer.encode(document).write(to: url, options: .atomic)
        remember(url)
    }

    package func remember(_ url: URL) {
        let path = url.standardizedFileURL.path
        let paths = recentFiles.filter { $0.standardizedFileURL.path != path }.map(\.path)
        settings.recentSessionFiles = Array(([path] + paths).prefix(recentLimit))
    }

    package func forget(_ url: URL) {
        let path = url.standardizedFileURL.path
        settings.recentSessionFiles = recentFiles.filter { $0.standardizedFileURL.path != path }.map(\.path)
    }

    package func clearRecent() { settings.recentSessionFiles = [] }
}

import Foundation

package struct BookmarkManager {
    private let file: URL

    package init(file: URL? = nil) { self.file = file ?? Paths.bookmarksFile }

    package func load() throws -> Bookmark {
        guard FileManager.default.fileExists(atPath: file.path) else {
            return Bookmark(type: .folder, name: "Bookmarks", list: [])
        }
        let root = try JSONDecoder().decode(Bookmark.self, from: Data(contentsOf: file))
        guard root.type == .folder else { throw CocoaError(.fileReadCorruptFile) }
        return root
    }

    package func save(_ root: Bookmark) throws {
        guard root.type == .folder else { throw CocoaError(.fileWriteInvalidFileName) }
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(root).write(to: file, options: .atomic)
    }

    package func add(_ bookmark: Bookmark, in folder: [Int]) throws {
        try edit(at: folder) { item in
            guard item.type == .folder else { return }
            item.list = (item.list ?? []) + [bookmark]
        }
    }

    package func replace(at path: [Int], with bookmark: Bookmark) throws {
        guard !path.isEmpty else { return }
        try edit(at: path) { $0 = bookmark }
    }

    package func remove(at path: [Int]) throws {
        guard let last = path.last else { return }
        try edit(at: Array(path.dropLast())) {
            guard $0.list?.indices.contains(last) == true else { return }
            $0.list?.remove(at: last)
        }
    }

    private func edit(at path: [Int], operation: (inout Bookmark) -> Void) throws {
        var root = try load()
        func visit(_ node: inout Bookmark, path: ArraySlice<Int>) throws {
            guard let index = path.first else { operation(&node); return }
            guard var children = node.list, children.indices.contains(index) else { throw CocoaError(.fileNoSuchFile) }
            try visit(&children[index], path: path.dropFirst())
            node.list = children
        }
        try visit(&root, path: path[...])
        try save(root)
    }
}

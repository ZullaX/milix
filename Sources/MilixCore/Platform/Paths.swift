// Port of: ../tilix/source/gx/tilix/constants.d (path config)
// License: MPL-2.0

import Foundation

// MARK: - PathConfiguration

struct PathConfiguration {
    var applicationSupport: URL

    static var current = PathConfiguration(
        applicationSupport: FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(Constants.applicationSupportSubpath, isDirectory: true)
    )
}

// MARK: - Paths

enum Paths {
    // MARK: Base

    /// Root Application Support directory for Tilix (~Library/Application Support/Tilix).
    /// Resolved from `PathConfiguration.current` and created lazily on first access.
    private static var baseURL: URL {
        // Ensure base directory exists
        let url = PathConfiguration.current.applicationSupport
        if !FileManager.default.fileExists(atPath: url.path) {
            try? FileManager.default.createDirectory(
                at: url,
                withIntermediateDirectories: true,
                attributes: nil
            )
        }
        return url
    }

    // MARK: Directories

    /// ~/Library/Application Support/Tilix/profiles
    static var profilesDir: URL {
        let url = baseURL.appendingPathComponent("profiles", isDirectory: true)
        createIfNeeded(url)
        return url
    }

    /// ~/Library/Application Support/Tilix/schemes — user-writable schemes directory
    static var schemesDir: URL {
        let url = baseURL.appendingPathComponent("schemes", isDirectory: true)
        createIfNeeded(url)
        return url
    }

    // MARK: Files

    /// ~/Library/Application Support/Tilix/bookmarks.json (for M09)
    static var bookmarksFile: URL {
        baseURL.appendingPathComponent("bookmarks.json")
    }

    // MARK: Bundled resources

    static var coreResources: Bundle {
        #if SWIFT_PACKAGE
        let packaged = Bundle.main.resourceURL.flatMap { Bundle(url: $0.appendingPathComponent("Milix_MilixCore.bundle")) }
        return packaged ?? .module
        #else
        return .main
        #endif
    }

    static var bundledSchemes: URL {
        coreResources.resourceURL?.appendingPathComponent("schemes", isDirectory: true)
            ?? URL(fileURLWithPath: "", isDirectory: false)
    }

    // MARK: Internal helpers

    private static func createIfNeeded(_ url: URL) {
        if !FileManager.default.fileExists(atPath: url.path) {
            try? FileManager.default.createDirectory(
                at: url,
                withIntermediateDirectories: true,
                attributes: nil
            )
        }
    }
}

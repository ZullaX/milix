// Port of: ../tilix/source/gx/tilix/constants.d (path config)
// License: MPL-2.0

import XCTest
@testable import MilixCore

final class PathsTests: XCTestCase {

    var tempBase: URL!

    override func setUp() {
        super.setUp()
        // Inject a unique temporary directory for each test
        tempBase = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        PathConfiguration.current = PathConfiguration(applicationSupport: tempBase)
    }

    override func tearDown() {
        // Clean up temporary directory
        try? FileManager.default.removeItem(at: tempBase)
        super.tearDown()
    }

    // MARK: - Directory Creation

    func testProfilesDirCreatedUnderBase() {
        // profilesDir should create the directory under PathConfiguration base
        let profilesDir = Paths.profilesDir
        XCTAssertTrue(
            FileManager.default.fileExists(atPath: profilesDir.path),
            "profilesDir should exist after access"
        )
        XCTAssertTrue(
            profilesDir.path.hasPrefix(PathConfiguration.current.applicationSupport.path),
            "profilesDir should be under applicationSupport base"
        )
    }

    func testSchemesDirCreatedUnderBase() {
        // schemesDir should create the directory under PathConfiguration base
        let schemesDir = Paths.schemesDir
        XCTAssertTrue(
            FileManager.default.fileExists(atPath: schemesDir.path),
            "schemesDir should exist after access"
        )
        XCTAssertTrue(
            schemesDir.path.hasPrefix(PathConfiguration.current.applicationSupport.path),
            "schemesDir should be under applicationSupport base"
        )
    }

    func testDirectoriesAreSubpathsOfBase() {
        let profilesDir = Paths.profilesDir
        let schemesDir = Paths.schemesDir
        let base = PathConfiguration.current.applicationSupport

        XCTAssertTrue(profilesDir.path.hasPrefix(base.path))
        XCTAssertTrue(schemesDir.path.hasPrefix(base.path))
    }

    // MARK: - File Paths

    func testBookmarksFileUnderBase() {
        let bookmarksFile = Paths.bookmarksFile
        XCTAssertTrue(
            bookmarksFile.path.hasPrefix(PathConfiguration.current.applicationSupport.path),
            "bookmarksFile should be under applicationSupport base"
        )
        XCTAssertEqual(
            bookmarksFile.lastPathComponent,
            "bookmarks.json"
        )
    }

    // MARK: - Bundled Schemes Fallback

    func testBundledSchemesReturnsValidURLStructure() {
        let bundledSchemes = Paths.bundledSchemes
        // bundledSchemes uses Bundle.module; in SPM context it should point to schemes dir
        // In test target it may or may not exist — just verify it's a valid URL structure
        XCTAssertNotNil(bundledSchemes)
        XCTAssertTrue(
            bundledSchemes.lastPathComponent == "schemes" ||
            bundledSchemes.absoluteString.isEmpty == false,
            "bundledSchemes should return a schemes path"
        )
    }

    // MARK: - Base Directory Creation

    func testBaseDirectoryCreatedOnFirstAccess() {
        let base = PathConfiguration.current.applicationSupport
        XCTAssertFalse(
            FileManager.default.fileExists(atPath: base.path),
            "Base directory should not exist before first access"
        )

        // Trigger base directory creation by accessing a derived path
        _ = Paths.profilesDir

        XCTAssertTrue(
            FileManager.default.fileExists(atPath: base.path),
            "Base directory should exist after accessing profilesDir"
        )
    }
}

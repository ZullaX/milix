import Foundation
import XCTest
@testable import Milix

final class InstallerCleanupTests: XCTestCase {
    func testInstalledLocationExcludesMountedAndBuildCopies() {
        let home = URL(fileURLWithPath: "/Users/test")
        for path in ["/Applications/Milix.app", "/Users/test/Applications/Milix.app"] {
            XCTAssertTrue(InstallerCleanup.isInstalled(URL(fileURLWithPath: path), home: home))
        }
        for path in ["/Volumes/Milix/Milix.app", "/tmp/Applications/Milix.app", "/Applications/Other/Milix.app"] {
            XCTAssertFalse(InstallerCleanup.isInstalled(URL(fileURLWithPath: path), home: home))
        }
    }

    func testOnlyUnambiguousMatchingReadOnlyInstallerIsOffered() throws {
        let fs = FileManager.default
        let root = fs.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let volumes = root.appendingPathComponent("Volumes")
        defer { try? fs.removeItem(at: root) }
        let installerID = UUID()

        func image(_ name: String, identifier: UUID, writable: Bool = false) throws -> [String: Any] {
            let mount = volumes.appendingPathComponent(name)
            let contents = mount.appendingPathComponent("Milix.app/Contents")
            try fs.createDirectory(at: contents, withIntermediateDirectories: true)
            let data = try PropertyListSerialization.data(fromPropertyList: [
                "CFBundleIdentifier": "io.github.milix.Milix",
                "CFBundlePackageType": "APPL",
                "MilixInstallerID": identifier.uuidString
            ], format: .xml, options: 0)
            try data.write(to: contents.appendingPathComponent("Info.plist"))
            let file = root.appendingPathComponent(name + ".dmg")
            try Data().write(to: file)
            return ["writeable": writable, "image-path": file.path,
                    "system-entities": [["mount-point": mount.path]]]
        }

        func match(_ images: [[String: Any]]) throws -> InstallerCleanup.MountedImage? {
            let data = try PropertyListSerialization.data(fromPropertyList: ["images": images], format: .xml, options: 0)
            return InstallerCleanup.match(in: data, identifier: installerID, volumes: volumes.path)
        }

        let correct = try image("Renamed Milix", identifier: installerID)
        let unrelated = try image("Another Milix", identifier: UUID())
        let writable = try image("Writable Milix", identifier: installerID, writable: true)
        XCTAssertNil(try match([unrelated, writable]))
        XCTAssertEqual(try match([unrelated, correct, writable])?.image.lastPathComponent, "Renamed Milix.dmg")
        XCTAssertNil(try match([correct, image("Duplicate", identifier: installerID)]))
    }
}

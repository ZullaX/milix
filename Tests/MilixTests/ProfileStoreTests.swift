// Tests for ProfileStore — CRUD on temp disk
// License: MPL-2.0

import XCTest
@testable import MilixCore

final class ProfileStoreTests: XCTestCase {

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

    // MARK: - First Run: Default Profile Created

    func testFirstRunCreatesDefaultProfile() {
        let store = ProfileStore()
        let ids = store.allProfileIDs()
        XCTAssertEqual(ids.count, 1, "First run should create exactly one profile")
        XCTAssertEqual(store.defaultProfileID, ids[0], "Default should point to the created profile")

        // Verify the profile file exists on disk
        let profilePath = Paths.profilesDir.appendingPathComponent("\(ids[0]).json")
        XCTAssertTrue(FileManager.default.fileExists(atPath: profilePath.path),
                      "Profile JSON file should exist on disk")

        // Verify index.json exists
        let indexPath = Paths.profilesDir.appendingPathComponent("index.json")
        XCTAssertTrue(FileManager.default.fileExists(atPath: indexPath.path),
                      "Index file should exist on disk")
    }

    func testDefaultProfileHasCorrectName() {
        let store = ProfileStore()
        let profile = store.profile(id: store.defaultProfileID)
        XCTAssertEqual(profile.name, "Default", "Default profile name should be 'Default'")
    }

    func testShellSelectionPersistsAndCopies() throws {
        let store = ProfileStore()
        let id = store.defaultProfileID
        var profile = store.profile(id: id)
        XCTAssertNil(profile.shellPath)
        profile.shellPath = "/bin/bash"
        try store.update(profile, id: id)

        let reloaded = ProfileStore()
        XCTAssertEqual(reloaded.profile(id: id).shellPath, "/bin/bash")
        XCTAssertNil(reloaded.createProfile(name: "New").shellPath)
        XCTAssertEqual(reloaded.duplicateProfile(id: id).shellPath, "/bin/bash")

        profile.shellPath = nil
        try reloaded.update(profile, id: id)
        XCTAssertNil(ProfileStore().profile(id: id).shellPath)
    }

    // MARK: - Create Profile

    func testCreateProfileAddsToList() {
        let store = ProfileStore()
        let initialCount = store.allProfileIDs().count
        let newProfile = store.createProfile(name: "Test Profile")

        XCTAssertTrue(store.allProfileIDs().contains(newProfile.id),
                      "New profile UUID should be in the list")
        XCTAssertEqual(store.allProfileIDs().count, initialCount + 1,
                      "Profile list should have one more entry")
    }

    func testCreateProfileWritesFileToDisk() {
        let store = ProfileStore()
        let newProfile = store.createProfile(name: "Disk Profile")
        let profilePath = Paths.profilesDir.appendingPathComponent("\(newProfile.id).json")

        XCTAssertTrue(FileManager.default.fileExists(atPath: profilePath.path),
                      "Profile JSON file should exist on disk")
    }

    func testCreateProfileHasDefaultValues() {
        let store = ProfileStore()
        let profile = store.createProfile(name: "Values Profile")

        XCTAssertEqual(profile.shortcut, "disabled")
        XCTAssertEqual(profile.defaultSizeColumns, 80)
        XCTAssertEqual(profile.defaultSizeRows, 24)
        XCTAssertEqual(profile.cursorShape, .block)
        XCTAssertEqual(profile.cursorBlinkMode, .off)
        XCTAssertEqual(profile.terminalBell, .sound)
        XCTAssertEqual(profile.allowBold, true)
        XCTAssertEqual(profile.boldIsBright, true)
        XCTAssertEqual(profile.rewrapOnResize, true)
        XCTAssertEqual(profile.useSystemFont, true)
        XCTAssertEqual(profile.font, "Monospace 12")
        XCTAssertEqual(profile.drawMargin, 80)
        XCTAssertEqual(profile.backgroundTransparencyPercent, 0)
        XCTAssertEqual(profile.dimTransparencyPercent, 0)
        XCTAssertEqual(profile.foregroundColor, "#00FF00")
        XCTAssertEqual(profile.backgroundColor, "#000000")
        XCTAssertEqual(profile.cursorColorsSet, false)
        XCTAssertEqual(profile.cursorBackgroundColor, "#000000")
        XCTAssertEqual(profile.cursorForegroundColor, "#ffffff")
        XCTAssertEqual(profile.highlightColorsSet, false)
        XCTAssertEqual(profile.highlightBackgroundColor, "#000000")
        XCTAssertEqual(profile.highlightForegroundColor, "#ffffff")
        XCTAssertEqual(profile.palette.count, 16, "Palette should have 16 colors")
        XCTAssertEqual(profile.useThemeColors, true)
        XCTAssertEqual(profile.showScrollbar, true)
        XCTAssertEqual(profile.scrollbackLines, 8192)
        XCTAssertEqual(profile.scrollbackUnlimited, false)
        XCTAssertEqual(profile.scrollOnKeystroke, true)
        XCTAssertEqual(profile.scrollOnOutput, false)
        XCTAssertEqual(profile.backspaceBinding, .asciiDelete)
        XCTAssertEqual(profile.deleteBinding, .deleteSequence)
        XCTAssertEqual(profile.cjkUtf8AmbiguousWidth, .narrow)
        XCTAssertEqual(profile.exitAction, .close)
        XCTAssertEqual(profile.loginShell, false)
        XCTAssertEqual(profile.useCustomCommand, false)
        XCTAssertEqual(profile.encoding, "UTF-8")
        XCTAssertTrue(profile.automaticSwitch.isEmpty)
        XCTAssertTrue(profile.customHyperlinks.isEmpty)
        XCTAssertTrue(profile.triggers.isEmpty)
        XCTAssertTrue(profile.badgeText.isEmpty)
        XCTAssertEqual(profile.badgeColor, "#ffffff")
        XCTAssertEqual(profile.badgeColorSet, false)
        XCTAssertEqual(profile.badgePosition, .northeast)
        XCTAssertEqual(profile.badgeUseSystemFont, true)
        XCTAssertEqual(profile.badgeFont, "Monospace 12")
        XCTAssertEqual(profile.notifySilenceEnabled, false)
        XCTAssertEqual(profile.notifySilenceThreshold, 0)
        XCTAssertEqual(profile.boldColor, "#ffffff")
        XCTAssertEqual(profile.boldColorSet, false)
    }

    // MARK: - Profile Retrieval

    func testProfileReturnsFields() {
        let store = ProfileStore()
        let defaultProfile = store.profile(id: store.defaultProfileID)
        let name = "My Custom Profile"
        let custom = store.createProfile(name: name)

        // Retrieve by ID — should return the same data
        let retrieved = store.profile(id: custom.id)
        XCTAssertEqual(retrieved.name, name)
        XCTAssertEqual(retrieved.id, custom.id)
        XCTAssertEqual(retrieved.font, "Monospace 12")
        XCTAssertEqual(retrieved.foregroundColor, "#00FF00")
        XCTAssertEqual(retrieved.backgroundColor, "#000000")
        XCTAssertEqual(retrieved.palette.count, 16)
    }

    func testProfileFallbackForMissingId() {
        let store = ProfileStore()
        // Request a UUID that was never created
        let missingProfile = store.profile(id: "nonexistent-uuid-0000")
        // Should fall back to default profile values
        XCTAssertEqual(missingProfile.name, "Default")
    }

    // MARK: - Duplicate Profile

    func testDuplicateProfileGivesNewId() {
        let store = ProfileStore()
        let original = store.profile(id: store.defaultProfileID)
        let duplicated = store.duplicateProfile(id: original.id)

        XCTAssertNotEqual(duplicated.id, original.id,
                         "Duplicated profile should have a different UUID")
        XCTAssertEqual(duplicated.name, original.name + " (Copy)",
                      "Duplicated profile name should have ' (Copy)' suffix")
    }

    func testDuplicateProfileCopiesFields() {
        let store = ProfileStore()
        // Create a profile with custom values
        let custom = store.createProfile(name: "Custom Source")
        // Manually modify it (simulate by checking the created values)
        XCTAssertEqual(custom.font, "Monospace 12")

        let duplicated = store.duplicateProfile(id: custom.id)
        XCTAssertEqual(duplicated.font, custom.font)
        XCTAssertEqual(duplicated.foregroundColor, custom.foregroundColor)
        XCTAssertEqual(duplicated.backgroundColor, custom.backgroundColor)
        XCTAssertEqual(duplicated.palette, custom.palette)
        XCTAssertEqual(duplicated.scrollbackLines, custom.scrollbackLines)
        XCTAssertEqual(duplicated.cursorShape, custom.cursorShape)
        XCTAssertEqual(duplicated.cursorBlinkMode, custom.cursorBlinkMode)
    }

    // MARK: - Delete Profile

    func testDeleteProfileRemovesFromIndex() {
        let store = ProfileStore()
        let initialCount = store.allProfileIDs().count
        let toDelete = store.createProfile(name: "To Delete")

        store.deleteProfile(id: toDelete.id)
        XCTAssertFalse(store.allProfileIDs().contains(toDelete.id),
                      "Deleted profile should not be in the list")
        XCTAssertEqual(store.allProfileIDs().count, initialCount,
                      "Profile list count should decrease by one")
    }

    func testDeleteProfileRemovesFile() {
        let store = ProfileStore()
        let toDelete = store.createProfile(name: "File Delete")
        let profilePath = Paths.profilesDir.appendingPathComponent("\(toDelete.id).json")

        XCTAssertTrue(FileManager.default.fileExists(atPath: profilePath.path))
        store.deleteProfile(id: toDelete.id)
        XCTAssertFalse(FileManager.default.fileExists(atPath: profilePath.path),
                      "Deleted profile file should be removed from disk")
    }

    func testDeleteDefaultProfileUpdatesDefault() {
        let store = ProfileStore()
        let extra = store.createProfile(name: "Extra")
        XCTAssertEqual(store.defaultProfileID, store.allProfileIDs()[0],
                      "First profile should be default")

        // Delete the first (default) profile
        let defaultId = store.defaultProfileID
        store.deleteProfile(id: defaultId)

        // Default should update to the remaining profile
        XCTAssertFalse(store.allProfileIDs().contains(defaultId))
        XCTAssertEqual(store.allProfileIDs().count, 1)
        XCTAssertEqual(store.defaultProfileID, store.allProfileIDs()[0])
    }

    // MARK: - Default Profile ID Get/Set

    func testDefaultProfileIDGetter() {
        let store = ProfileStore()
        let id1 = store.defaultProfileID
        let ids = store.allProfileIDs()
        XCTAssertTrue(ids.contains(id1), "Default ID should be in the profile list")
    }

    func testDefaultProfileIDSetterPersists() {
        let store = ProfileStore()
        let extra = store.createProfile(name: "Second")
        let newDefault = store.allProfileIDs()[1]

        store.defaultProfileID = newDefault
        XCTAssertEqual(store.defaultProfileID, newDefault)

        // Verify it's persisted in index.json by re-reading
        let indexPath = Paths.profilesDir.appendingPathComponent("index.json")
        guard let data = try? Data(contentsOf: indexPath),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let defaultId = json["default"] as? String else {
            XCTFail("Index file should be readable")
            return
        }
        XCTAssertEqual(defaultId, newDefault, "Index file should have updated default")
    }

    func testDefaultProfileIDSetterRejectsUnknownId() {
        let store = ProfileStore()
        let unknownId = "unknown-uuid-0000"
        let originalDefault = store.defaultProfileID

        store.defaultProfileID = unknownId
        XCTAssertEqual(store.defaultProfileID, originalDefault,
                      "Setting unknown ID should not change default")
    }

    // MARK: - Round-Trip (Recreate Store from Same Directory)

    func testRoundTripPreservesProfiles() {
        let store1 = ProfileStore()
        let _ = store1.createProfile(name: "Round1")
        let _ = store1.createProfile(name: "Round2")
        let originalIds = store1.allProfileIDs()
        let originalDefault = store1.defaultProfileID

        // Create a new store instance on the same directory
        let store2 = ProfileStore()

        XCTAssertEqual(store2.allProfileIDs(), originalIds,
                      "Profile list should be identical after recreation")
        XCTAssertEqual(store2.defaultProfileID, originalDefault,
                      "Default profile should be preserved")

        // Verify each profile can be read back
        for id in originalIds {
            let profile = store2.profile(id: id)
            XCTAssertFalse(profile.name.isEmpty, "Profile \(id) should have a name")
        }
    }

    func testRoundTripPreservesProfileFields() {
        let store1 = ProfileStore()
        let custom = store1.createProfile(name: "Fields Test")

        // Re-read via new store
        let store2 = ProfileStore()
        let retrieved = store2.profile(id: custom.id)

        XCTAssertEqual(retrieved.name, custom.name)
        XCTAssertEqual(retrieved.font, custom.font)
        XCTAssertEqual(retrieved.foregroundColor, custom.foregroundColor)
        XCTAssertEqual(retrieved.backgroundColor, custom.backgroundColor)
        XCTAssertEqual(retrieved.palette, custom.palette)
        XCTAssertEqual(retrieved.scrollbackLines, custom.scrollbackLines)
    }

    // MARK: - Stub: findProfileID

    func testFindProfileIDReturnsNil() {
        let store = ProfileStore()
        XCTAssertNil(store.findProfileID(username: "testuser", hostname: "testhost", directory: "/home/testuser"),
                      "findProfileID should always return nil (stub)")
    }

    // MARK: - No Real Application Support

    func testWritesToTempNotRealSupport() {
        let store = ProfileStore()
        let _ = store.createProfile(name: "Safety Check")

        // Verify the profiles directory is under our temp base, not real Application Support
        let profilesDir = Paths.profilesDir
        XCTAssertTrue(profilesDir.path.hasPrefix(tempBase.path),
                      "Profiles should be written under temp directory, not real Application Support")
    }
}

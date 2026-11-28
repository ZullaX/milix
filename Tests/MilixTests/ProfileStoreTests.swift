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
        XCTAssertEqual(ids, ["2b7c4080-0ddd-46c5-8f23-563fd3ba789d"])
        XCTAssertEqual(store.resolveProfileID("2b7c4080-0ddd-46c5-8f23-563fd789d"), ids.first)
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

    func testTilixDefaultProfileResolvesToExistingLegacyProfile() throws {
        let legacyID = "2b7c4080-0ddd-46c5-8f23-563fd789d"
        let tilixID = "2b7c4080-0ddd-46c5-8f23-563fd3ba789d"
        let directory = Paths.profilesDir
        try Data("""
        {"list":["\(legacyID)"],"default":"\(legacyID)"}
        """.utf8).write(to: directory.appendingPathComponent("index.json"))
        var profile = Profile.defaultProfile()
        profile.id = legacyID
        profile.name = "My existing profile"
        try JSONEncoder().encode(profile).write(to: directory.appendingPathComponent("\(legacyID).json"))

        let store = ProfileStore()
        let otherProfile = store.createProfile(name: "Other")
        store.defaultProfileID = otherProfile.id
        let resolved = try XCTUnwrap(store.resolveProfileID(tilixID))
        XCTAssertEqual(resolved, legacyID)
        XCTAssertEqual(store.profile(id: resolved).name, profile.name)
        XCTAssertEqual(store.defaultProfileID, otherProfile.id)
    }

    func testImportTilixDumpKeepsExistingProfilesAndDoesNotImportCommands() throws {
        let store = ProfileStore()
        let existingID = store.defaultProfileID
        let newID = "09f37031-a750-4bfc-a40b-383f852d6d2d"
        let dump = tempBase.appendingPathComponent("profiles.dconf")
        try """
        [/]
        theme-variant='dark'
        [profiles]
        default='\(newID)'
        [profiles/\(existingID)]
        visible-name="Linux 'Default'"
        foreground-color='rgb(2, 16, 255)'
        background-color='#abc'
        cursor-background-color='rgba(100%, 20%, 0%, 0.5)'
        bold-color='GREEN'
        badge-color='Light Slate Gray'
        palette=['#2e2e34343636', '#cc0000', '#fff800000', 'gray42', 'RebeccaPurple']
        cursor-shape='ibeam'
        use-custom-command=true
        custom-command='echo unexpected'
        triggers=['^ready$,ExecuteCommand,echo unexpected', '^ready$,UpdateTitle,Ready', '^ready$,SendText,ignored', '^ready$,UpdateBadge,OK']
        custom-hyperlinks=['https?://example.org,open $0,true']
        [profiles/\(newID)]
        visible-name='Build'
        default-size-columns=120
        cell-width-scale=1.25
        automatic-switch=['host:/opt/pkg', 'other:/opt/sub']
        """.write(to: dump, atomically: true, encoding: .utf8)

        let imported = try store.importTilixProfiles(from: dump)
        XCTAssertEqual(imported.count, 2)
        XCTAssertNotEqual(imported[0].id, existingID)
        XCTAssertEqual(imported[0].name, "Linux 'Default'")
        XCTAssertEqual(imported[0].foregroundColor, "#0210ff")
        XCTAssertEqual(imported[0].backgroundColor, "#aabbcc")
        XCTAssertEqual(imported[0].cursorBackgroundColor, "#ff330080")
        XCTAssertEqual(imported[0].boldColor, "#008000")
        XCTAssertEqual(imported[0].badgeColor, "#778899")
        XCTAssertEqual(imported[0].palette, ["#2e3436", "#cc0000", "#ff8000", "#6b6b6b", "#663399"])
        XCTAssertEqual(imported[0].cursorShape, .ibeam)
        XCTAssertFalse(imported[0].useCustomCommand)
        XCTAssertEqual(imported[0].triggers, ["^ready$,UpdateTitle,Ready", "^ready$,UpdateBadge,OK"])
        XCTAssertEqual(imported[0].customHyperlinks, ["https?://example.org,open $0,true"])
        XCTAssertEqual(imported[1].id, newID)
        XCTAssertEqual(imported[1].defaultSizeColumns, 120)
        XCTAssertEqual(imported[1].cellWidthScale, 1.25)
        XCTAssertEqual(imported[1].automaticSwitch, ["host:/opt/pkg", "other:/opt/sub"])
        XCTAssertEqual(store.defaultProfileID, existingID)
        let reloaded = ProfileStore()
        XCTAssertEqual(reloaded.profile(id: newID), imported[1])
        XCTAssertEqual(reloaded.profile(id: existingID).name, "Default")

        let withCommands = try TilixConfigurationImport.decode(String(contentsOf: dump, encoding: .utf8),
                                                                includeCommands: true)
        XCTAssertTrue(withCommands[0].useCustomCommand)
        XCTAssertEqual(withCommands[0].customCommand, "echo unexpected")
        XCTAssertEqual(withCommands[0].triggers, [
            "^ready$,ExecuteCommand,echo unexpected", "^ready$,UpdateTitle,Ready",
            "^ready$,SendText,ignored", "^ready$,UpdateBadge,OK"
        ])

        try "[profiles/\(newID)]\nvisible-name='unclosed\n".write(to: dump, atomically: true, encoding: .utf8)
        XCTAssertThrowsError(try store.importTilixProfiles(from: dump))
        XCTAssertEqual(store.allProfileIDs().count, 3)
    }

    func testImportTilixDumpRestoresSchemaValuesForListedProfilesWithoutSections() throws {
        let defaultTilix = "2b7c4080-0ddd-46c5-8f23-563fd3ba789d"
        let custom = "09f37031-a750-4bfc-a40b-383f852d6d2d"
        let profiles = try TilixConfigurationImport.decode("""
        [/]
        list=['\(defaultTilix)', '\(custom)']
        [\(custom)]
        visible-name='Custom'
        """)
        XCTAssertEqual(profiles.map(\.id), [defaultTilix, custom])
        XCTAssertEqual(profiles.map(\.name), ["Default", "Custom"])
        XCTAssertEqual(profiles.map(\.cursorBlinkMode), [.system, .system])
        XCTAssertEqual(profiles.map { $0.palette.first }, ["#2e3436", "#2e3436"])
        XCTAssertEqual(profiles.map(\.defaultSizeColumns), [80, 80])
    }

    func testImportTilixGlobalSettingsAppliesOnlyRootOverridesAndValidatesBeforeWriting() throws {
        let suite = "Milix.Tests.ImportGlobals." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = AppSettings(defaults: defaults)
        settings.sidebarOnRight = true
        settings.useTabs = false
        settings.backgroundImage = "/existing.png"
        try FileManager.default.createDirectory(at: tempBase, withIntermediateDirectories: true)
        let dump = tempBase.appendingPathComponent("settings.dconf")
        try """
        [/]
        use-tabs=true
        window-style='borderless'
        menu-accelerator-enabled=false
        paste-strip-first-char=true
        advanced-paste-space-count=8
        quake-height-percent=int32 55
        quake-keep-on-top=false
        quake-window-position='bottom'
        background-image='/nonexistent/Milix/tilix-background.png'
        background-image-mode='tile'
        background-image-scale='nearest'
        theme-variant='dark'
        tab-position='bottom'
        new-instance-mode='new-session'
        search-default-match-entire-word=true
        app-title='Tilix: ${sessionName}'
        custom-hyperlinks=['ID-[0-9]+,open $0,false']
        encodings=['UTF-8', 'KOI8-R', 'IBM864']
        recent-session-files=['/tmp/Second Session.tilix', '/tmp/First.tilix']
        triggers=['^done$,SendNotification,Done', '^done$,RunProcess,ignored', '^done$,InsertPassword,ignored']
        triggers-lines=int32 40
        trigger-unlimit-lines=true
        [profiles]
        sidebar-on-right=false
        """.write(to: dump, atomically: true, encoding: .utf8)
        try TilixConfigurationImport.applyGlobalSettings(from: dump, to: settings)
        XCTAssertTrue(settings.useTabs)
        XCTAssertTrue(settings.sidebarOnRight)
        XCTAssertEqual(settings.themeVariant, .dark)
        XCTAssertEqual(settings.tabPosition, .bottom)
        XCTAssertEqual(settings.newInstanceMode, .newSession)
        XCTAssertTrue(settings.searchDefaultMatchEntireWord)
        XCTAssertEqual(settings.appTitle, "Tilix: ${sessionName}")
        XCTAssertEqual(settings.windowStyle, .borderless)
        XCTAssertFalse(settings.menuAcceleratorEnabled)
        XCTAssertTrue(settings.pasteStripFirstChar)
        XCTAssertEqual(settings.advancedPasteSpaceCount, 8)
        XCTAssertEqual(settings.quakeHeightPercent, 55)
        XCTAssertFalse(settings.quakeKeepOnTop)
        XCTAssertEqual(settings.quakeWindowPosition, .bottom)
        XCTAssertEqual(settings.backgroundImage, "/existing.png")
        XCTAssertEqual(settings.backgroundImageMode, .tile)
        XCTAssertEqual(settings.backgroundImageScale, .nearest)
        XCTAssertEqual(settings.customHyperlinks, ["ID-[0-9]+,open $0,false"])
        XCTAssertEqual(settings.encodings, ["UTF-8", "KOI8-R", "IBM864"])
        XCTAssertEqual(settings.recentSessionFiles, ["/tmp/Second Session.tilix", "/tmp/First.tilix"])
        XCTAssertEqual(settings.triggersLines, 40)
        XCTAssertTrue(settings.triggerUnlimitLines)
        XCTAssertEqual(settings.triggers, ["^done$,SendNotification,Done"])

        try TilixConfigurationImport.applyGlobalSettings(from: dump, to: settings, includeCommands: true)
        XCTAssertEqual(settings.triggers, [
            "^done$,SendNotification,Done", "^done$,RunProcess,ignored", "^done$,InsertPassword,ignored"
        ])

        try "[/]\ncustom-hyperlinks=@as []\n".write(to: dump, atomically: true, encoding: .utf8)
        try TilixConfigurationImport.applyGlobalSettings(from: dump, to: settings)
        XCTAssertTrue(settings.customHyperlinks.isEmpty)
        XCTAssertEqual(settings.encodings, ["UTF-8", "KOI8-R", "IBM864"])
        XCTAssertEqual(settings.triggersLines, 40)

        try "[/]\nuse-tabs=false\ntheme-variant='unknown'\n".write(to: dump, atomically: true, encoding: .utf8)
        XCTAssertThrowsError(try TilixConfigurationImport.applyGlobalSettings(from: dump, to: settings))
        XCTAssertTrue(settings.useTabs)
        XCTAssertEqual(settings.themeVariant, .dark)

        try "[/]\nuse-tabs=false\nquake-height-percent=101\n".write(to: dump, atomically: true, encoding: .utf8)
        XCTAssertThrowsError(try TilixConfigurationImport.applyGlobalSettings(from: dump, to: settings))
        XCTAssertTrue(settings.useTabs)
        XCTAssertEqual(settings.quakeHeightPercent, 55)

        let image = tempBase.appendingPathComponent("background file.png")
        try Data().write(to: image)
        try "[/]\nbackground-image='\(image.path)'\n".write(to: dump, atomically: true, encoding: .utf8)
        try TilixConfigurationImport.applyGlobalSettings(from: dump, to: settings)
        XCTAssertEqual(settings.backgroundImage, image.path)

        try "[/]\nbackground-image=''\n".write(to: dump, atomically: true, encoding: .utf8)
        try TilixConfigurationImport.applyGlobalSettings(from: dump, to: settings)
        XCTAssertTrue(settings.backgroundImage.isEmpty)

        try #"""
        [/]
        app-title='Caf\u00E9 \U0001F680\a\b\f\v'
        recent-session-files=['/tmp/\u00e9.tilix', '/tmp/space\ name.tilix']
        """#.write(to: dump, atomically: true, encoding: .utf8)
        try TilixConfigurationImport.applyGlobalSettings(from: dump, to: settings)
        XCTAssertEqual(settings.appTitle, "Café 🚀\u{7}\u{8}\u{C}\u{B}")
        XCTAssertEqual(settings.recentSessionFiles, ["/tmp/é.tilix", "/tmp/space name.tilix"])

        try #"""
        [/]
        use-tabs=false
        app-title='\uD800'
        """#.write(to: dump, atomically: true, encoding: .utf8)
        XCTAssertThrowsError(try TilixConfigurationImport.applyGlobalSettings(from: dump, to: settings))
        XCTAssertTrue(settings.useTabs)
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

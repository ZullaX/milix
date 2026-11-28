// Port of: ../tilix/source/gx/tilix/preferences.d (ProfileManager / prfMgr)
// License: MPL-2.0

import Foundation

/// Index file stored alongside profile JSON files.
/// Format: { "list": ["uuid", ...], "default": "uuid" }
private struct ProfileIndex: Codable {
    var list: [String]
    var `default`: String
}

/// Stores and manages Tilix terminal profiles.
/// Port of Linux `ProfileManager` / `prfMgr` from preferences.d.
/// Persisted as JSON files in `Paths.profilesDir` via `PathConfiguration.current`.
package final class ProfileStore {
    package static let didChange = Notification.Name("TilixProfileStoreDidChange")

    // MARK: - Static / Shared

    static let defaultProfileUUID = "2b7c4080-0ddd-46c5-8f23-563fd3ba789d"
    private static let legacyDefaultProfileID = "2b7c4080-0ddd-46c5-8f23-563fd789d"

    static func portableProfileID(_ id: String) -> String {
        id == legacyDefaultProfileID ? defaultProfileUUID : id
    }

    package func resolveProfileID(_ id: String) -> String? {
        if index.list.contains(id) { return id }
        let canonicalID = Self.portableProfileID(id)
        return index.list.first { Self.portableProfileID($0) == canonicalID }
    }

    // MARK: - Initialization

    /// Creates or loads the profile store.
    /// On first run (empty index), creates a Default profile and initializes the index.
    package init() {
        // Ensure profiles directory exists
        _ = Paths.profilesDir

        // Load or create index
        if let index = Self.loadIndex() {
            self.index = index
        } else {
            // First run: create default profile
            var defaultProfile = Profile.defaultProfile()
            defaultProfile.id = Self.defaultProfileUUID
            self.index = ProfileIndex(list: [defaultProfile.id], default: defaultProfile.id)
            saveIndex()
            let profileJSON = Self.profilePath(for: defaultProfile.id)
            try? Self.encode(defaultProfile, to: profileJSON)
        }
    }

    // MARK: - Public API

    /// Returns all profile UUIDs in the store (ordered as stored)
    package func allProfileIDs() -> [String] {
        return index.list
    }

    /// Returns the profile with the given ID, or the default profile if not found.
    package func profile(id: String) -> Profile {
        let path = Self.profilePath(for: id)
        if let profile = try? Self.decode(Profile.self, from: path) {
            return profile
        }
        // Fallback: return default profile if the requested one doesn't exist on disk
        return Profile.defaultProfile()
    }

    /// Convenience alias for `profile(id:)`
    func profile(forID id: String) -> Profile {
        return profile(id: id)
    }

    /// Creates a new profile with the given name and returns it.
    /// New profile gets a unique UUID, default field values, and is added to the list.
    /// Not set as default unless it's the first profile.
    @discardableResult
    package func createProfile(name: String) -> Profile {
        let profile = Profile.defaultProfile()
        let mutableProfile = profile
        let name = name

        // Update mutable profile's identity and name
        let updatedProfile = Profile(
            id: mutableProfile.id,
            profilesList: index.list,
            defaultProfileID: index.default,
            name: name,
            shortcut: mutableProfile.shortcut,
            defaultSizeColumns: mutableProfile.defaultSizeColumns,
            defaultSizeRows: mutableProfile.defaultSizeRows,
            cellHeightScale: mutableProfile.cellHeightScale,
            cellWidthScale: mutableProfile.cellWidthScale,
            cursorBlinkMode: mutableProfile.cursorBlinkMode,
            cursorShape: mutableProfile.cursorShape,
            textBlinkMode: mutableProfile.textBlinkMode,
            terminalBell: mutableProfile.terminalBell,
            allowBold: mutableProfile.allowBold,
            boldIsBright: mutableProfile.boldIsBright,
            rewrapOnResize: mutableProfile.rewrapOnResize,
            useSystemFont: mutableProfile.useSystemFont,
            font: mutableProfile.font,
            drawMargin: mutableProfile.drawMargin,
            backgroundTransparencyPercent: mutableProfile.backgroundTransparencyPercent,
            dimTransparencyPercent: mutableProfile.dimTransparencyPercent,
            foregroundColor: mutableProfile.foregroundColor,
            backgroundColor: mutableProfile.backgroundColor,
            cursorColorsSet: mutableProfile.cursorColorsSet,
            cursorBackgroundColor: mutableProfile.cursorBackgroundColor,
            cursorForegroundColor: mutableProfile.cursorForegroundColor,
            highlightColorsSet: mutableProfile.highlightColorsSet,
            highlightBackgroundColor: mutableProfile.highlightBackgroundColor,
            highlightForegroundColor: mutableProfile.highlightForegroundColor,
            palette: mutableProfile.palette,
            useThemeColors: mutableProfile.useThemeColors,
            showScrollbar: mutableProfile.showScrollbar,
            scrollbackLines: mutableProfile.scrollbackLines,
            scrollbackUnlimited: mutableProfile.scrollbackUnlimited,
            scrollOnKeystroke: mutableProfile.scrollOnKeystroke,
            scrollOnOutput: mutableProfile.scrollOnOutput,
            backspaceBinding: mutableProfile.backspaceBinding,
            deleteBinding: mutableProfile.deleteBinding,
            cjkUtf8AmbiguousWidth: mutableProfile.cjkUtf8AmbiguousWidth,
            terminalTitle: mutableProfile.terminalTitle,
            selectByWordChars: mutableProfile.selectByWordChars,
            exitAction: mutableProfile.exitAction,
            shellPath: mutableProfile.shellPath,
            loginShell: mutableProfile.loginShell,
            useCustomCommand: mutableProfile.useCustomCommand,
            customCommand: mutableProfile.customCommand,
            encoding: mutableProfile.encoding,
            automaticSwitch: mutableProfile.automaticSwitch,
            customHyperlinks: mutableProfile.customHyperlinks,
            triggers: mutableProfile.triggers,
            badgeText: mutableProfile.badgeText,
            badgeColor: mutableProfile.badgeColor,
            badgeColorSet: mutableProfile.badgeColorSet,
            badgePosition: mutableProfile.badgePosition,
            badgeUseSystemFont: mutableProfile.badgeUseSystemFont,
            badgeFont: mutableProfile.badgeFont,
            notifySilenceEnabled: mutableProfile.notifySilenceEnabled,
            notifySilenceThreshold: mutableProfile.notifySilenceThreshold,
            boldColor: mutableProfile.boldColor,
            boldColorSet: mutableProfile.boldColorSet
        )

        // Add to index
        index.list.append(updatedProfile.id)
        if index.list.count == 1 {
            // First profile becomes default
            index.default = updatedProfile.id
        }
        saveIndex()

        // Write profile JSON
        let profilePath = Self.profilePath(for: updatedProfile.id)
        try? Self.encode(updatedProfile, to: profilePath)
        notifyChange()

        return updatedProfile
    }

    package func importTilixProfiles(from url: URL, includeCommands: Bool = false) throws -> [Profile] {
        let imported = try TilixConfigurationImport.decode(String(contentsOf: url, encoding: .utf8),
                                                         includeCommands: includeCommands)
        var updatedIndex = index
        var written: [URL] = []
        do {
            let profiles = try imported.map { source in
                var profile = source
                if resolveProfileID(profile.id) != nil
                    || updatedIndex.list.contains(where: { $0.caseInsensitiveCompare(profile.id) == .orderedSame })
                    || FileManager.default.fileExists(atPath: Self.profilePath(for: profile.id).path) {
                    profile.id = UUID().uuidString
                }
                updatedIndex.list.append(profile.id)
                let path = Self.profilePath(for: profile.id)
                try JSONEncoder().encode(profile).write(to: path, options: .atomic)
                written.append(path)
                return profile
            }
            let indexPath = Paths.profilesDir.appendingPathComponent("index.json")
            try JSONEncoder().encode(updatedIndex).write(to: indexPath, options: .atomic)
            index = updatedIndex
            notifyChange()
            return profiles
        } catch {
            for path in written { try? FileManager.default.removeItem(at: path) }
            throw error
        }
    }

    package func update(_ profile: Profile, id: String) throws {
        guard index.list.contains(id) else { throw CocoaError(.fileNoSuchFile) }
        var updated = profile
        updated.id = id
        try Self.encode(updated, to: Self.profilePath(for: id))
        notifyChange()
    }

    /// Deletes the profile with the given ID.
    /// Removes it from the index list and deletes its JSON file.
    /// If the deleted profile was the default, sets the first remaining as default.
    package func deleteProfile(id: String) {
        // Remove from index list
        guard index.list.count > 1, index.list.contains(id) else { return }
        index.list.removeAll { $0 == id }

        // If deleted profile was default and there are remaining profiles,
        // set the first remaining as default
        if id == index.default && !index.list.isEmpty {
            index.default = index.list[0]
        }

        saveIndex()

        // Delete the profile JSON file
        let profilePath = Self.profilePath(for: id)
        try? FileManager.default.removeItem(at: profilePath)
        notifyChange()
    }

    /// The UUID of the default profile.
    /// Getter returns the current default; setter updates the index and persists it.
    package var defaultProfileID: String {
        get {
            return index.default
        }
        set {
            // Only update if the new UUID is in the list
            if index.list.contains(newValue) {
                index.default = newValue
                saveIndex()
                notifyChange()
            }
        }
    }

    /// Duplicates the profile with the given ID, creating a new profile
    /// with a new UUID and a copied set of field values.
    /// The new profile's name is "<original name> (Copy)".
    /// Not set as default.
    @discardableResult
    package func duplicateProfile(id: String) -> Profile {
        let source = profile(id: id)
        let copiedProfile = Profile(
            id: UUID().uuidString,
            profilesList: [], // Will be set by createProfile
            defaultProfileID: index.default,
            name: source.name + " (Copy)",
            shortcut: source.shortcut,
            defaultSizeColumns: source.defaultSizeColumns,
            defaultSizeRows: source.defaultSizeRows,
            cellHeightScale: source.cellHeightScale,
            cellWidthScale: source.cellWidthScale,
            cursorBlinkMode: source.cursorBlinkMode,
            cursorShape: source.cursorShape,
            textBlinkMode: source.textBlinkMode,
            terminalBell: source.terminalBell,
            allowBold: source.allowBold,
            boldIsBright: source.boldIsBright,
            rewrapOnResize: source.rewrapOnResize,
            useSystemFont: source.useSystemFont,
            font: source.font,
            drawMargin: source.drawMargin,
            backgroundTransparencyPercent: source.backgroundTransparencyPercent,
            dimTransparencyPercent: source.dimTransparencyPercent,
            foregroundColor: source.foregroundColor,
            backgroundColor: source.backgroundColor,
            cursorColorsSet: source.cursorColorsSet,
            cursorBackgroundColor: source.cursorBackgroundColor,
            cursorForegroundColor: source.cursorForegroundColor,
            highlightColorsSet: source.highlightColorsSet,
            highlightBackgroundColor: source.highlightBackgroundColor,
            highlightForegroundColor: source.highlightForegroundColor,
            palette: source.palette,
            useThemeColors: source.useThemeColors,
            showScrollbar: source.showScrollbar,
            scrollbackLines: source.scrollbackLines,
            scrollbackUnlimited: source.scrollbackUnlimited,
            scrollOnKeystroke: source.scrollOnKeystroke,
            scrollOnOutput: source.scrollOnOutput,
            backspaceBinding: source.backspaceBinding,
            deleteBinding: source.deleteBinding,
            cjkUtf8AmbiguousWidth: source.cjkUtf8AmbiguousWidth,
            terminalTitle: source.terminalTitle,
            selectByWordChars: source.selectByWordChars,
            exitAction: source.exitAction,
            shellPath: source.shellPath,
            loginShell: source.loginShell,
            useCustomCommand: source.useCustomCommand,
            customCommand: source.customCommand,
            encoding: source.encoding,
            automaticSwitch: source.automaticSwitch,
            customHyperlinks: source.customHyperlinks,
            triggers: source.triggers,
            badgeText: source.badgeText,
            badgeColor: source.badgeColor,
            badgeColorSet: source.badgeColorSet,
            badgePosition: source.badgePosition,
            badgeUseSystemFont: source.badgeUseSystemFont,
            badgeFont: source.badgeFont,
            notifySilenceEnabled: source.notifySilenceEnabled,
            notifySilenceThreshold: source.notifySilenceThreshold,
            boldColor: source.boldColor,
            boldColorSet: source.boldColorSet
        )

        // Add to index
        index.list.append(copiedProfile.id)
        saveIndex()

        // Write profile JSON
        let profilePath = Self.profilePath(for: copiedProfile.id)
        try? Self.encode(copiedProfile, to: profilePath)
        notifyChange()

        return copiedProfile
    }

    package func findProfileID(username: String, hostname: String, directory: String) -> String? {
        allProfileIDs().first { id in
            profile(id: id).automaticSwitch.contains {
                AutomaticProfileSwitcher.matches($0, username: username, hostname: hostname, directory: directory)
            }
        }
    }

    private func notifyChange() {
        NotificationCenter.default.post(name: Self.didChange, object: self)
    }

    // MARK: - Private Helpers

    /// Current index state
    private var index: ProfileIndex

    private static func profilePath(for uuid: String) -> URL {
        return Paths.profilesDir.appendingPathComponent("\(uuid).json")
    }

    private static func loadIndex() -> ProfileIndex? {
        let indexPath = Paths.profilesDir.appendingPathComponent("index.json")
        guard let data = try? Data(contentsOf: indexPath) else {
            return nil
        }
        return try? JSONDecoder().decode(ProfileIndex.self, from: data)
    }

    private func saveIndex() {
        let indexPath = Paths.profilesDir.appendingPathComponent("index.json")
        if let data = try? JSONEncoder().encode(index) {
            try? data.write(to: indexPath)
        }
    }

    private static func encode<T: Encodable>(_ value: T, to url: URL) throws {
        let data = try JSONEncoder().encode(value)
        try data.write(to: url)
    }

    private static func decode<T: Decodable>(_ type: T.Type, from url: URL) throws -> T {
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(type, from: data)
    }
}

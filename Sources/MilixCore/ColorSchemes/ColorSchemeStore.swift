// Port of: ../tilix/source/gx/tilix/colorschemes.d (loadScheme, loadColorSchemes, applySchemeToProfile)
// License: MPL-2.0

import Foundation
import CryptoKit

// MARK: - ColorSchemeStore

/// Static store for bundled and user color schemes.
/// Port of the Tilix colorschemes module.
package enum ColorSchemeStore {

    // MARK: - Bundled schemes

    /// Loads all bundled colour-scheme JSON files from the resource bundle.
    /// Silently skips files that cannot be parsed as valid JSON or decoded as ColorScheme.
    static func loadBundled() -> [ColorScheme] {
        var schemes: [ColorScheme] = []
        let url = Paths.bundledSchemes

        // Guard against invalid resource URL (missing resource bundle).
        guard url.isFileURL, !url.path.isEmpty, FileManager.default.fileExists(atPath: url.path) else {
            return schemes
        }

        guard let fileUrls = try? FileManager.default.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: nil,
            options: .skipsHiddenFiles
        ) else {
            return schemes
        }

        for fileUrl in fileUrls.sorted(by: { $0.lastPathComponent < $1.lastPathComponent })
            where fileUrl.pathExtension.lowercased() == "json" {
            if let scheme = decodeSafe(fileUrl) {
                schemes.append(scheme)
            }
        }

        // Sort by name, matching D code: sort!("a.name < b.name")(schemes)
        schemes.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        return schemes
    }

    // MARK: - User schemes

    /// Loads colour-scheme JSON files from the user schemes directory.
    /// Silently skips files that cannot be parsed or decoded.
    static func loadUser() -> [ColorScheme] {
        var schemes: [ColorScheme] = []
        let url = Paths.schemesDir

        guard FileManager.default.fileExists(atPath: url.path) else {
            return schemes
        }

        guard let fileUrls = try? FileManager.default.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: nil,
            options: .skipsHiddenFiles
        ) else {
            return schemes
        }

        for fileUrl in fileUrls.sorted(by: { $0.lastPathComponent < $1.lastPathComponent })
            where fileUrl.pathExtension.lowercased() == "json" {
            if let scheme = decodeSafe(fileUrl) {
                schemes.append(scheme)
            }
        }

        schemes.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        return schemes
    }

    // MARK: - Combined

    /// Returns all schemes, with a user scheme taking precedence over a bundled scheme of the same name.
    package static func allSchemes() -> [ColorScheme] {
        let bundled = loadBundled()
        let user = loadUser()

        // Collect user names for dedup
        let userNames = Set(user.map { $0.name })

        // Bundled schemes, minus those shadowed by user
        let filteredBundled = bundled.filter { !userNames.contains($0.name) }

        var userByName: [String: ColorScheme] = [:]
        for scheme in user { userByName[scheme.name] = scheme }
        return (filteredBundled + Array(userByName.values)).sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    /// Looks up a scheme by its name. Returns nil if not found.
    static func scheme(named name: String) -> ColorScheme? {
        return allSchemes().first { $0.name == name }
    }

    // MARK: - Apply

    /// Extracts the base profile values represented by a scheme.
    static func apply(_ scheme: ColorScheme?, values: inout [String: Any]) {
        guard let scheme else { return }
        values["palette"] = scheme.palette
        values["use-theme-colors"] = scheme.useThemeColors
        guard !scheme.useThemeColors else { return }
        values["foreground-color"] = scheme.foregroundColor
        values["background-color"] = scheme.backgroundColor
    }

    package static func apply(_ scheme: ColorScheme, to profile: inout Profile) {
        profile.useThemeColors = scheme.useThemeColors
        profile.palette = scheme.palette
        guard !scheme.useThemeColors else { return }
        profile.foregroundColor = scheme.foregroundColor ?? profile.foregroundColor
        profile.backgroundColor = scheme.backgroundColor ?? profile.backgroundColor
        profile.highlightColorsSet = scheme.useHighlightColor ?? false
        if profile.highlightColorsSet, let color = scheme.highlightForeground { profile.highlightForegroundColor = color }
        if profile.highlightColorsSet, let color = scheme.highlightBackground { profile.highlightBackgroundColor = color }
        profile.cursorColorsSet = scheme.useCursorColor ?? false
        if profile.cursorColorsSet, let color = scheme.cursorForeground { profile.cursorForegroundColor = color }
        if profile.cursorColorsSet, let color = scheme.cursorBackground { profile.cursorBackgroundColor = color }
        profile.badgeColorSet = scheme.useBadgeColor ?? false
        if profile.badgeColorSet, let color = scheme.badgeColor { profile.badgeColor = color }
        profile.boldColorSet = scheme.useBoldColor ?? false
        if profile.boldColorSet, let color = scheme.boldColor { profile.boldColor = color }
    }

    package static func matching(_ profile: Profile, among schemes: [ColorScheme]) -> ColorScheme? {
        let current = ColorScheme(profile: profile, name: "")
        let currentPalette = current.palette.map(normalizedColor)
        let currentColors = enabledColors(current)
        return schemes.first { scheme in
            guard current.useThemeColors == scheme.useThemeColors,
                  currentPalette == scheme.palette.map(normalizedColor) else { return false }
            let candidateColors = enabledColors(scheme)
            return zip(currentColors, candidateColors).allSatisfy { actual, expected in
                guard actual.count == expected.count else { return false }
                return zip(actual, expected).allSatisfy { actualColor, expectedColor in
                    expectedColor == nil || actualColor == expectedColor
                }
            }
        }
    }

    private static func enabledColors(_ scheme: ColorScheme) -> [[String?]] {
        [
            scheme.useThemeColors ? [] : [scheme.foregroundColor, scheme.backgroundColor],
            scheme.useHighlightColor == true ? [scheme.highlightForeground, scheme.highlightBackground] : [],
            scheme.useCursorColor == true ? [scheme.cursorForeground, scheme.cursorBackground] : [],
            scheme.useBadgeColor == true ? [scheme.badgeColor] : [],
            scheme.useBoldColor == true ? [scheme.boldColor] : []
        ].map { $0.map { $0.map(normalizedColor) } }
    }

    package static func importScheme(from url: URL) throws -> ColorScheme {
        let scheme = try decode(url)
        let digest = SHA256.hash(data: Data(scheme.name.utf8)).map { String(format: "%02x", $0) }.joined()
        let directory = Paths.schemesDir
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try save(scheme, to: directory.appendingPathComponent("~imported-\(digest).json"))
        return scheme
    }

    package static func export(_ profile: Profile, name: String, to url: URL) throws {
        try save(ColorScheme(profile: profile, name: name), to: url)
    }

    private static func save(_ scheme: ColorScheme, to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(scheme).write(to: url, options: .atomic)
    }

    private static func normalizedColor(_ value: String) -> String {
        let color = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if color.count == 9, color.hasSuffix("ff") { return String(color.dropLast(2)) }
        return color
    }

    private static func decode(_ url: URL) throws -> ColorScheme {
        let scheme = try JSONDecoder().decode(ColorScheme.self, from: Data(contentsOf: url))
        guard !scheme.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              scheme.palette.count == 16 else {
            throw CocoaError(.fileReadCorruptFile, userInfo: [NSURLErrorKey: url])
        }
        return scheme
    }

    private static func decodeSafe(_ url: URL) -> ColorScheme? {
        do {
            return try decode(url)
        } catch {
            print("[ColorSchemeStore] Failed to decode scheme \(url.lastPathComponent): \(error.localizedDescription)")
            return nil
        }
    }
}

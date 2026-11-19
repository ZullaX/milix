// Port of: ../tilix/source/gx/tilix/colorschemes.d (loadScheme, loadColorSchemes, applySchemeToProfile)
// License: MPL-2.0

import Foundation

// MARK: - ColorSchemeStore

/// Static store for bundled and user color schemes.
/// Port of the Tilix colorschemes module.
enum ColorSchemeStore {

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

        for fileUrl in fileUrls where fileUrl.pathExtension.lowercased() == "json" {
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

        for fileUrl in fileUrls where fileUrl.pathExtension.lowercased() == "json" {
            if let scheme = decodeSafe(fileUrl) {
                schemes.append(scheme)
            }
        }

        schemes.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        return schemes
    }

    // MARK: - Combined

    /// Returns all schemes: bundled + user.
    /// User schemes with the same name as a bundled scheme override the bundled one
    /// (first occurrence wins, so bundled comes first and is overridden by user).
    static func allSchemes() -> [ColorScheme] {
        let bundled = loadBundled()
        let user = loadUser()

        // Collect user names for dedup
        let userNames = Set(user.map { $0.name })

        // Bundled schemes, minus those shadowed by user
        let filteredBundled = bundled.filter { !userNames.contains($0.name) }

        return filteredBundled + user
    }

    /// Looks up a scheme by its name. Returns nil if not found.
    static func scheme(named name: String) -> ColorScheme? {
        return allSchemes().first { $0.name == name }
    }

    // MARK: - Apply

    /// Applies a colour scheme's values into `values` dictionary.
    /// Keys written match the Tilix/ GNOME Terminal colour-scheme JSON format:
    ///   - foreground-color  (if scheme has one)
    ///   - background-color  (if scheme has one)
    ///   - palette
    ///   - use-theme-colors  (always)
    ///
    /// When `scheme` is `nil`, the dictionary is left untouched.
    /// If the scheme has no foreground/background (e.g. linux.json),
    /// those keys are omitted so the terminal falls back to defaults.
    static func apply(_ scheme: ColorScheme?, values: inout [String: Any]) {
        guard let scheme = scheme else { return }

        values["use-theme-colors"] = scheme.useThemeColors

        if let fg = scheme.foregroundColor {
            values["foreground-color"] = fg
        }
        if let bg = scheme.backgroundColor {
            values["background-color"] = bg
        }

        values["palette"] = scheme.palette16()
    }

    // MARK: - Private

    /// Attempts to decode a ColorScheme from a file URL.
    /// Returns nil and prints a warning on any failure (malformed JSON, missing fields, etc.).
    private static func decodeSafe(_ url: URL) -> ColorScheme? {
        guard let data = try? Data(contentsOf: url) else {
            print("[ColorSchemeStore] Cannot read scheme file: \(url.path)")
            return nil
        }

        do {
            return try JSONDecoder().decode(ColorScheme.self, from: data)
        } catch {
            print("[ColorSchemeStore] Failed to decode scheme \(url.lastPathComponent): \(error.localizedDescription)")
            return nil
        }
    }
}

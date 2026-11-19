// Port of: ../tilix/source/gx/tilix/colorschemes.d (ColorScheme class)
// License: MPL-2.0

import Foundation

// MARK: - ColorScheme

/// A Tilix color scheme loaded from JSON.
/// Mirrors `ColorScheme` from colorschemes.d; id is derived from name.
struct ColorScheme: Codable, Equatable, Identifiable {
    /// Stable identifier derived from scheme name (used for dedup).
    var id: String

    /// Display name of the scheme.
    var name: String

    /// Optional human-readable comment.
    var comment: String?

    /// Whether to use the system theme for foreground/background.
    var useThemeColors: Bool

    /// Optional foreground hex color (#RRGGBB or #RRGGBBAA).
    var foregroundColor: String?

    /// Optional background hex color (#RRGGBB or #RRGGBBAA).
    var backgroundColor: String?

    /// Palette of 16 terminal colors.
    var palette: [String]

    // MARK: - CodingKeys

    enum CodingKeys: String, CodingKey {
        case name
        case comment
        case useThemeColors = "use-theme-colors"
        case foregroundColor = "foreground-color"
        case backgroundColor = "background-color"
        case palette
    }

    // MARK: - Init

    init(name: String,
         comment: String? = nil,
         useThemeColors: Bool = false,
         foregroundColor: String? = nil,
         backgroundColor: String? = nil,
         palette: [String] = []) {
        self.id = name
        self.name = name
        self.comment = comment
        self.useThemeColors = useThemeColors
        self.foregroundColor = foregroundColor
        self.backgroundColor = backgroundColor
        self.palette = palette
    }

    // MARK: - Codable

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decode(String.self, forKey: .name)
        id = name
        comment = try container.decodeIfPresent(String.self, forKey: .comment)
        useThemeColors = try container.decode(Bool.self, forKey: .useThemeColors)
        foregroundColor = try container.decodeIfPresent(String.self, forKey: .foregroundColor)
        backgroundColor = try container.decodeIfPresent(String.self, forKey: .backgroundColor)
        let rawPalette = try container.decode([String].self, forKey: .palette)
        palette = Self.normalizePalette(rawPalette)
    }

    // MARK: - Methods

    /// Returns the palette normalised to exactly 16 elements.
    /// Pads with empty strings if fewer than 16; truncates if more.
    func palette16() -> [String] {
        Self.normalizePalette(palette)
    }

    // MARK: - Equatable

    static func == (lhs: ColorScheme, rhs: ColorScheme) -> Bool {
        lhs.id == rhs.id
    }

    // MARK: - Private

    private static func normalizePalette(_ raw: [String]) -> [String] {
        var result = Array(raw.prefix(16))
        while result.count < 16 {
            result.append("")
        }
        return result
    }
}

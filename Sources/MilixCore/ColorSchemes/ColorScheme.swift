// Port of: ../tilix/source/gx/tilix/colorschemes.d (ColorScheme class)
// License: MPL-2.0

import Foundation

/// A Tilix color scheme loaded from the original application's JSON format.
package struct ColorScheme: Codable, Equatable, Identifiable {
    package var id: String { name }
    package var name: String
    var comment: String?
    var useThemeColors: Bool
    var foregroundColor: String?
    var backgroundColor: String?
    var palette: [String]
    var useHighlightColor: Bool?
    var highlightForeground: String?
    var highlightBackground: String?
    var useCursorColor: Bool?
    var cursorForeground: String?
    var cursorBackground: String?
    var useBadgeColor: Bool?
    var badgeColor: String?
    var useBoldColor: Bool?
    var boldColor: String?

    enum CodingKeys: String, CodingKey {
        case name
        case comment
        case useThemeColors = "use-theme-colors"
        case foregroundColor = "foreground-color"
        case backgroundColor = "background-color"
        case palette
        case useHighlightColor = "use-highlight-color"
        case highlightForeground = "highlight-foreground-color"
        case highlightBackground = "highlight-background-color"
        case useCursorColor = "use-cursor-color"
        case cursorForeground = "cursor-foreground-color"
        case cursorBackground = "cursor-background-color"
        case useBadgeColor = "use-badge-color"
        case badgeColor = "badge-color"
        case useBoldColor = "use-bold-color"
        case boldColor = "bold-color"
    }

    init(profile: Profile, name: String) {
        self.name = name
        useThemeColors = profile.useThemeColors
        foregroundColor = profile.foregroundColor
        backgroundColor = profile.backgroundColor
        palette = profile.palette
        useHighlightColor = profile.highlightColorsSet
        highlightForeground = profile.highlightForegroundColor
        highlightBackground = profile.highlightBackgroundColor
        useCursorColor = profile.cursorColorsSet
        cursorForeground = profile.cursorForegroundColor
        cursorBackground = profile.cursorBackgroundColor
        useBadgeColor = profile.badgeColorSet
        badgeColor = profile.badgeColor
        useBoldColor = profile.boldColorSet
        boldColor = profile.boldColor
    }

    package static func == (lhs: ColorScheme, rhs: ColorScheme) -> Bool {
        lhs.id == rhs.id
    }
}

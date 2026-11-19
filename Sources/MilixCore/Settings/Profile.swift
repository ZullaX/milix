// Port of: ../tilix/source/gx/tilix/preferences.d (Profile)
// License: MPL-2.0

import Foundation

/// Struct representing a Tilix terminal profile.
/// Mirrors all keys from `com.gexperts.Tilix.Profile` gschema.
struct Profile: Codable, Equatable, Identifiable {
    // MARK: - Identity

    var id: String

    // MARK: - Inherited from SettingsList (internal)

    /// UUID list of all profile keys (internal GSettings mechanism)
    var profilesList: [String]
    /// UUID of the default profile (internal GSettings mechanism)
    var defaultProfileID: String

    // MARK: - Profile-specific keys

    /// Visible human-readable name
    var name: String

    /// Keyboard shortcut to switch to this profile
    var shortcut: String

    /// Default number of columns (range: 16-511)
    var defaultSizeColumns: Int

    /// Default number of rows (range: 4-511)
    var defaultSizeRows: Int

    /// Scale factor for cell height, line spacing (1.0-2.0)
    var cellHeightScale: Double

    /// Scale factor for cell width, letter spacing (1.0-2.0)
    var cellWidthScale: Double

    /// Cursor blink mode
    var cursorBlinkMode: CursorBlinkMode

    /// Cursor shape
    var cursorShape: CursorShape

    /// Text blinking mode
    var textBlinkMode: TextBlinkMode

    /// Terminal bell behavior
    var terminalBell: BellMode

    /// Allow bold text
    var allowBold: Bool

    /// Bold is also bright
    var boldIsBright: Bool

    /// Rewrap terminal contents on resize
    var rewrapOnResize: Bool

    /// Use system monospace font
    var useSystemFont: Bool

    /// Pango font name and size
    var font: String

    /// Draw margin line at column (0 = no margin)
    var drawMargin: Int

    /// Background transparency percent (0-100)
    var backgroundTransparencyPercent: Int

    /// Dim transparency percent (0-100)
    var dimTransparencyPercent: Int

    /// Foreground (text) color
    var foregroundColor: String

    /// Background color
    var backgroundColor: String

    /// Use custom cursor colors
    var cursorColorsSet: Bool

    /// Custom cursor background color
    var cursorBackgroundColor: String

    /// Custom cursor foreground color
    var cursorForegroundColor: String

    /// Use custom highlight colors
    var highlightColorsSet: Bool

    /// Custom highlight background color
    var highlightBackgroundColor: String

    /// Custom highlight foreground color
    var highlightForegroundColor: String

    /// Palette — 16 colors as #RRGGBB strings
    var palette: [String]

    /// Use colors from theme
    var useThemeColors: Bool

    /// Show scrollbar
    var showScrollbar: Bool

    /// Number of scrollback lines
    var scrollbackLines: Int

    /// Unlimited scrollback
    var scrollbackUnlimited: Bool

    /// Scroll to bottom on keystroke
    var scrollOnKeystroke: Bool

    /// Scroll to bottom on output
    var scrollOnOutput: Bool

    /// Backspace binding
    var backspaceBinding: EraseBinding

    /// Delete binding
    var deleteBinding: EraseBinding

    /// CJK UTF-8 ambiguous character width
    var cjkUtf8AmbiguousWidth: CjkWidth

    /// Terminal title template string
    var terminalTitle: String

    /// Characters considered part of word selection
    var selectByWordChars: String

    /// Exit action when child command terminates
    var exitAction: ExitAction

    /// Launch as login shell
    var loginShell: Bool

    /// Use custom command instead of shell
    var useCustomCommand: Bool

    /// Custom command string
    var customCommand: String

    /// Encoding
    var encoding: String

    /// Automatic switch hostname:value pairs
    var automaticSwitch: [String]

    /// Custom hyperlinks regex+launcher
    var customHyperlinks: [String]

    /// Trigger definitions
    var triggers: [String]

    /// Badge text
    var badgeText: String

    /// Badge color
    var badgeColor: String

    /// Use custom badge color
    var badgeColorSet: Bool

    /// Badge position quadrant
    var badgePosition: Quadrant

    /// Use system monospace font for badge
    var badgeUseSystemFont: Bool

    /// Badge font Pango name and size
    var badgeFont: String

    /// Enable activity monitoring
    var notifySilenceEnabled: Bool

    /// Silence threshold in seconds
    var notifySilenceThreshold: Int

    /// Custom bold color
    var boldColor: String

    /// Use custom bold color
    var boldColorSet: Bool

    // MARK: - Default Profile

    /// Creates the default profile with gschema-matching defaults.
    static func defaultProfile() -> Profile {
        Profile(
            id: UUID().uuidString,
            profilesList: [],
            defaultProfileID: "",
            name: "Default",
            shortcut: "disabled",
            defaultSizeColumns: 80,
            defaultSizeRows: 24,
            cellHeightScale: 1.0,
            cellWidthScale: 1.0,
            cursorBlinkMode: .system,
            cursorShape: .block,
            textBlinkMode: .always,
            terminalBell: .sound,
            allowBold: true,
            boldIsBright: true,
            rewrapOnResize: true,
            useSystemFont: true,
            font: "Monospace 12",
            drawMargin: 80,
            backgroundTransparencyPercent: 0,
            dimTransparencyPercent: 0,
            foregroundColor: "#00FF00",
            backgroundColor: "#000000",
            cursorColorsSet: false,
            cursorBackgroundColor: "#000000",
            cursorForegroundColor: "#ffffff",
            highlightColorsSet: false,
            highlightBackgroundColor: "#000000",
            highlightForegroundColor: "#ffffff",
            palette: [
                "#343636",
                "#cc0000",
                "#4e9a06",
                "#c4a000",
                "#3465a4",
                "#75507b",
                "#06989a",
                "#d3d7cf",
                "#555753",
                "#ef2929",
                "#8ae234",
                "#fce94f",
                "#729fcf",
                "#ad7fa8",
                "#34e2e2",
                "#eeeeec"
            ],
            useThemeColors: true,
            showScrollbar: true,
            scrollbackLines: 8192,
            scrollbackUnlimited: false,
            scrollOnKeystroke: true,
            scrollOnOutput: false,
            backspaceBinding: .asciiDelete,
            deleteBinding: .deleteSequence,
            cjkUtf8AmbiguousWidth: .narrow,
            terminalTitle: "${id}: ${title}",
            selectByWordChars: "-,./?%&#:\"",
            exitAction: .close,
            loginShell: false,
            useCustomCommand: false,
            customCommand: "",
            encoding: "UTF-8",
            automaticSwitch: [],
            customHyperlinks: [],
            triggers: [],
            badgeText: "",
            badgeColor: "#ffffff",
            badgeColorSet: false,
            badgePosition: .northeast,
            badgeUseSystemFont: true,
            badgeFont: "Monospace 12",
            notifySilenceEnabled: false,
            notifySilenceThreshold: 0,
            boldColor: "#ffffff",
            boldColorSet: false
        )
    }

    // MARK: - CodingKeys

    enum CodingKeys: String, CodingKey {
        // Identity
        case id
        // Inherited from SettingsList
        case profilesList = "list"
        case defaultProfileID = "default"
        // Profile-specific keys
        case name = "visible-name"
        case shortcut
        case defaultSizeColumns
        case defaultSizeRows
        case cellHeightScale
        case cellWidthScale
        case cursorBlinkMode
        case cursorShape
        case textBlinkMode
        case terminalBell
        case allowBold
        case boldIsBright
        case rewrapOnResize
        case useSystemFont
        case font
        case drawMargin
        case backgroundTransparencyPercent
        case dimTransparencyPercent
        case foregroundColor
        case backgroundColor
        case cursorColorsSet
        case cursorBackgroundColor
        case cursorForegroundColor
        case highlightColorsSet
        case highlightBackgroundColor
        case highlightForegroundColor
        case palette
        case useThemeColors
        case showScrollbar
        case scrollbackLines
        case scrollbackUnlimited
        case scrollOnKeystroke
        case scrollOnOutput
        case backspaceBinding
        case deleteBinding
        case cjkUtf8AmbiguousWidth
        case terminalTitle
        case selectByWordChars
        case exitAction
        case loginShell
        case useCustomCommand
        case customCommand
        case encoding
        case automaticSwitch
        case customHyperlinks
        case triggers
        case badgeText
        case badgeColor
        case badgeColorSet
        case badgePosition
        case badgeUseSystemFont
        case badgeFont
        case notifySilenceEnabled
        case notifySilenceThreshold
        case boldColor
        case boldColorSet
    }
}

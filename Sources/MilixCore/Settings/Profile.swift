// Port of: ../tilix/source/gx/tilix/preferences.d (Profile)
// License: MPL-2.0

import Foundation

/// Struct representing a Tilix terminal profile.
/// Mirrors all keys from `com.gexperts.Tilix.Profile` gschema.
package struct Profile: Codable, Equatable, Identifiable {
    // MARK: - Identity

    package var id: String

    // MARK: - Inherited from SettingsList (internal)

    /// UUID list of all profile keys (internal GSettings mechanism)
    package var profilesList: [String]
    /// UUID of the default profile (internal GSettings mechanism)
    package var defaultProfileID: String

    // MARK: - Profile-specific keys

    /// Visible human-readable name
    package var name: String

    /// Keyboard shortcut to switch to this profile
    package var shortcut: String

    /// Default number of columns (range: 16-511)
    package var defaultSizeColumns: Int

    /// Default number of rows (range: 4-511)
    package var defaultSizeRows: Int

    /// Scale factor for cell height, line spacing (1.0-2.0)
    package var cellHeightScale: Double

    /// Scale factor for cell width, letter spacing (1.0-2.0)
    package var cellWidthScale: Double

    /// Cursor blink mode
    package var cursorBlinkMode: CursorBlinkMode

    /// Cursor shape
    package var cursorShape: CursorShape

    /// Text blinking mode
    package var textBlinkMode: TextBlinkMode

    /// Terminal bell behavior
    package var terminalBell: BellMode

    /// Allow bold text
    package var allowBold: Bool

    /// Bold is also bright
    package var boldIsBright: Bool

    /// Rewrap terminal contents on resize
    package var rewrapOnResize: Bool

    /// Use system monospace font
    package var useSystemFont: Bool

    /// Pango font name and size
    package var font: String

    /// Draw margin line at column (0 = no margin)
    package var drawMargin: Int

    /// Background transparency percent (0-100)
    package var backgroundTransparencyPercent: Int

    /// Dim transparency percent (0-100)
    package var dimTransparencyPercent: Int

    /// Foreground (text) color
    package var foregroundColor: String

    /// Background color
    package var backgroundColor: String

    /// Use custom cursor colors
    package var cursorColorsSet: Bool

    /// Custom cursor background color
    package var cursorBackgroundColor: String

    /// Custom cursor foreground color
    package var cursorForegroundColor: String

    /// Use custom highlight colors
    package var highlightColorsSet: Bool

    /// Custom highlight background color
    package var highlightBackgroundColor: String

    /// Custom highlight foreground color
    package var highlightForegroundColor: String

    /// Palette — 16 colors as #RRGGBB strings
    package var palette: [String]

    /// Use colors from theme
    package var useThemeColors: Bool

    /// Show scrollbar
    package var showScrollbar: Bool

    /// Number of scrollback lines
    package var scrollbackLines: Int

    /// Unlimited scrollback
    package var scrollbackUnlimited: Bool

    /// Scroll to bottom on keystroke
    package var scrollOnKeystroke: Bool

    /// Scroll to bottom on output
    package var scrollOnOutput: Bool

    /// Backspace binding
    package var backspaceBinding: EraseBinding

    /// Delete binding
    package var deleteBinding: EraseBinding

    /// CJK UTF-8 ambiguous character width
    package var cjkUtf8AmbiguousWidth: CjkWidth

    /// Terminal title template string
    package var terminalTitle: String

    /// Characters considered part of word selection
    package var selectByWordChars: String

    /// Exit action when child command terminates
    package var exitAction: ExitAction

    /// An executable shell selected for this profile, or the system login shell when absent.
    package var shellPath: String? = nil

    /// Launch as login shell
    package var loginShell: Bool

    /// Use custom command instead of shell
    package var useCustomCommand: Bool

    /// Custom command string
    package var customCommand: String

    /// Encoding
    package var encoding: String

    /// Automatic switch hostname:value pairs
    package var automaticSwitch: [String]

    /// Custom hyperlinks regex+launcher
    package var customHyperlinks: [String]

    /// Trigger definitions
    package var triggers: [String]

    /// Badge text
    package var badgeText: String

    /// Badge color
    package var badgeColor: String

    /// Use custom badge color
    package var badgeColorSet: Bool

    /// Badge position quadrant
    package var badgePosition: Quadrant

    /// Use system monospace font for badge
    package var badgeUseSystemFont: Bool

    /// Badge font Pango name and size
    package var badgeFont: String

    /// Enable activity monitoring
    package var notifySilenceEnabled: Bool

    /// Silence threshold in seconds
    package var notifySilenceThreshold: Int

    /// Custom bold color
    package var boldColor: String

    /// Use custom bold color
    package var boldColorSet: Bool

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
            cursorBlinkMode: .off,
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
        case shellPath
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

// Port of: ../tilix/data/gsettings/com.gexperts.Tilix.gschema.xml
// License: MPL-2.0

import Foundation

// MARK: - gschema Enum Value Types

/// Enum values for `com.gexperts.Tilix.ThemeVariant`
package enum ThemeVariant: String, CaseIterable {
  case system = "system"
  case light = "light"
  case dark = "dark"
}

/// Enum values for `com.gexperts.Tilix.Background.Image.Mode`
package enum BackgroundImageMode: String, CaseIterable {
  case scale = "scale"
  case tile = "tile"
  case center = "center"
  case stretch = "stretch"
}

/// Enum values for `com.gexperts.Tilix.Background.Image.Scale`
package enum BackgroundImageScale: String, CaseIterable {
  case fast = "fast"
  case good = "good"
  case best = "best"
  case nearest = "nearest"
  case bilinear = "bilinear"
}

/// Enum values for `com.gexperts.Tilix.Bell.Mode`
package enum BellMode: String, CaseIterable, Codable {
  case none = "none"
  case sound = "sound"
  case icon = "icon"
  case iconSound = "icon-sound"
}

/// Enum values for `com.gexperts.Tilix.NewInstance.Mode`
package enum NewInstanceMode: String, CaseIterable {
  case newWindow = "new-window"
  case newSession = "new-session"
  case splitRight = "split-right"
  case splitDown = "split-down"
  case focusWindow = "focus-window"
}

/// Enum values for `com.gexperts.Tilix.Terminal.Title`
package enum TerminalTitle: String, CaseIterable {
  case normal = "normal"
  case small = "small"
  case none = "none"
}

/// Enum values for `com.gexperts.Tilix.Cursor.BlinkMode`
public enum CursorBlinkMode: String, CaseIterable, Codable {
  case system = "system"
  case on = "on"
  case off = "off"
}

/// Enum values for `com.gexperts.Tilix.Cursor.Shape`
public enum CursorShape: String, CaseIterable, Codable {
  case block = "block"
  case ibeam = "ibeam"
  case underline = "underline"
}

/// Enum values for `com.gexperts.Tilix.Text.BlinkMode`
package enum TextBlinkMode: String, CaseIterable, Codable {
  case never = "never"
  case focused = "focused"
  case unfocused = "unfocused"
  case always = "always"
}

/// Enum values for `com.gexperts.Tilix.CJKWidth`
package enum CjkWidth: String, CaseIterable, Codable {
  case narrow = "narrow"
  case wide = "wide"
}

/// Enum values for `com.gexperts.Tilix.EraseBinding`
package enum EraseBinding: String, CaseIterable, Codable {
  case auto = "auto"
  case asciiBackspace = "ascii-backspace"
  case asciiDelete = "ascii-delete"
  case deleteSequence = "delete-sequence"
  case tty = "tty"
}

/// Enum values for `com.gexperts.Tilix.ExitAction`
package enum ExitAction: String, CaseIterable, Codable {
  case close = "close"
  case restart = "restart"
  case hold = "hold"
}

/// Enum values for `com.gexperts.Tilix.Quadrant`
package enum Quadrant: String, CaseIterable, Codable {
  case northwest = "northwest"
  case northeast = "northeast"
  case southwest = "southwest"
  case southeast = "southeast"
}

/// Enum values for `com.gexperts.Tilix.Alignment`
package enum Alignment: String, CaseIterable {
  case left = "left"
  case center = "center"
  case right = "right"
}

/// Enum values for `com.gexperts.Window.Style`
package enum WindowStyle: String, CaseIterable {
  case normal = "normal"
  case disableCsd = "disable-csd"
  case disableCsdHideToolbar = "disable-csd-hide-toolbar"
  case borderless = "borderless"
}

/// Enum values for `com.gexperts.Tilix.Position`
package enum Position: String, CaseIterable {
  case left = "left"
  case right = "right"
  case top = "top"
  case bottom = "bottom"
}

/// Enum values for `com.gexperts.Tilix.QuakePosition`
package enum QuakePosition: String, CaseIterable {
  case top = "top"
  case bottom = "bottom"
}

// MARK: - App Settings Keys

/// Global preference keys used by Milix.
/// Keys shared with Tilix retain their original gschema names.
enum AppSettingKey: String, CaseIterable {
  case windowState = "window-state"
  case windowSaveState = "window-save-state"
  case windowStyle = "window-style"
  case appTitle = "app-title"
  case autoHideMouse = "auto-hide-mouse"
  case promptOnNewSession = "prompt-on-new-session"
  case promptOnClose = "prompt-on-close"
  case promptOnCloseProcess = "prompt-on-close-process"
  case promptOnDeleteProfile = "prompt-on-delete-profile"
  case sessionName = "session-name"
  case enableTransparency = "enable-transparency"
  case terminalTitleStyle = "terminal-title-style"
  case terminalTitleShowWhenSingle = "terminal-title-show-when-single"
  case enableWideHandle = "enable-wide-handle"
  case closeWithLastSession = "close-with-last-session"
  case useOverlayScrollbar = "use-overlay-scrollbar"
  case interfaceLanguage = "interface-language"
  case themeVariant = "theme-variant"
  case newInstanceMode = "new-instance-mode"
  case notifyOnProcessComplete = "notify-on-process-complete"
  case menuAcceleratorEnabled = "menu-accelerator-enabled"
  case middleClickClose = "middle-click-close"
  case controlScrollZoom = "control-scroll-zoom"
  case acceleratorsEnabled = "accelerators-enabled"
  case unsafePasteAlert = "unsafe-paste-alert"
  case pasteStripFirstChar = "paste-strip-first-char"
  case pasteStripTrailingWhitespace = "paste-strip-trailing-whitespace"
  case pasteAdvancedDefault = "paste-advanced-default"
  case copyOnSelect = "copy-on-select"
  case searchDefaultMatchCase = "search-default-match-case"
  case searchDefaultMatchEntireWord = "search-default-match-entire-word"
  case searchDefaultMatchAsRegex = "search-default-match-as-regex"
  case alwaysUseRegexInSearch = "always-use-regex-in-search"
  case searchDefaultWrapAround = "search-default-wrap-around"
  case encodings = "encodings"
  case warnVteConfigIssue = "warn-vte-config-issue"
  case focusFollowMouse = "focus-follow-mouse"
  case backgroundImage = "background-image"
  case backgroundImageMode = "background-image-mode"
  case backgroundImageScale = "background-image-scale"
  case passwordIncludeReturn = "password-include-return"
  case bookmarkIncludeReturn = "bookmark-include-return"
  case sidebarOnRight = "sidebar-on-right"
  case quakeHeightPercent = "quake-height-percent"
  case quakeWidthPercent = "quake-width-percent"
  case quakeActiveMonitor = "quake-active-monitor"
  case quakeSpecificMonitor = "quake-specific-monitor"
  case quakeShowOnAllWorkspaces = "quake-show-on-all-workspaces"
  case quakeGlobalHotkey = "quake-global-hotkey"
  case quakeHotkeyStatus = "quake-hotkey-status"
  case quakeDisableAnimation = "quake-disable-animation"
  case quakeHideLoseFocus = "quake-hide-lose-focus"
  case quakeHideLoseFocusDelay = "quake-hide-lose-focus-delay"
  case quakeAlignment = "quake-alignment"
  case quakeHideHeaderbar = "quake-hide-headerbar"
  case quakeTabPosition = "quake-tab-position"
  case quakeKeepOnTop = "quake-keep-on-top"
  case quakeWindowPosition = "quake-window-position"
  case advancedPasteReplaceTabs = "advanced-paste-replace-tabs"
  case advancedPasteSpaceCount = "advanced-paste-space-count"
  case advancedPasteReplaceCrlf = "advanced-paste-replace-crlf"
  case recentSessionFiles = "recent-session-files"
  case setProxyEnv = "set-proxy-env"
  case controlClickTitlebar = "control-click-titlebar"
  case processMonitor = "process-monitor"
  case customHyperlinks = "custom-hyperlinks"
  case triggers = "triggers"
  case triggersLines = "triggers-lines"
  case triggerUnlimitLines = "trigger-unlimit-lines"
  case useTabs = "use-tabs"
  case tabPosition = "tab-position"
}

// MARK: - Profile Settings Keys

/// All keys defined in `com.gexperts.Tilix.Profile` schema (including inherited
/// `list` and `default` from `com.gexperts.Tilix.SettingsList`).
/// Each rawValue is the exact key name from the gschema XML.
enum ProfileKey: String, CaseIterable {
  // Inherited from SettingsList
  case list = "list"
  case defaultKey = "default"
  // Profile-specific keys
  case visibleName = "visible-name"
  case shortcut = "shortcut"
  case defaultSizeColumns = "default-size-columns"
  case defaultSizeRows = "default-size-rows"
  case cellHeightScale = "cell-height-scale"
  case cellWidthScale = "cell-width-scale"
  case cursorBlinkMode = "cursor-blink-mode"
  case cursorShape = "cursor-shape"
  case textBlinkMode = "text-blink-mode"
  case terminalBell = "terminal-bell"
  case allowBold = "allow-bold"
  case boldIsBright = "bold-is-bright"
  case rewrapOnResize = "rewrap-on-resize"
  case useSystemFont = "use-system-font"
  case font = "font"
  case drawMargin = "draw-margin"
  case backgroundTransparencyPercent = "background-transparency-percent"
  case dimTransparencyPercent = "dim-transparency-percent"
  case foregroundColor = "foreground-color"
  case backgroundColor = "background-color"
  case cursorColorsSet = "cursor-colors-set"
  case cursorBackgroundColor = "cursor-background-color"
  case cursorForegroundColor = "cursor-foreground-color"
  case highlightColorsSet = "highlight-colors-set"
  case highlightBackgroundColor = "highlight-background-color"
  case highlightForegroundColor = "highlight-foreground-color"
  case palette = "palette"
  case useThemeColors = "use-theme-colors"
  case showScrollbar = "show-scrollbar"
  case scrollbackLines = "scrollback-lines"
  case scrollbackUnlimited = "scrollback-unlimited"
  case scrollOnKeystroke = "scroll-on-keystroke"
  case scrollOnOutput = "scroll-on-output"
  case backspaceBinding = "backspace-binding"
  case deleteBinding = "delete-binding"
  case cjkUtf8AmbiguousWidth = "cjk-utf8-ambiguous-width"
  case terminalTitle = "terminal-title"
  case selectByWordChars = "select-by-word-chars"
  case exitAction = "exit-action"
  case loginShell = "login-shell"
  case useCustomCommand = "use-custom-command"
  case customCommand = "custom-command"
  case encoding = "encoding"
  case automaticSwitch = "automatic-switch"
  case customHyperlinks = "custom-hyperlinks"
  case triggers = "triggers"
  case badgeText = "badge-text"
  case badgeColor = "badge-color"
  case badgeColorSet = "badge-color-set"
  case badgePosition = "badge-position"
  case badgeUseSystemFont = "badge-use-system-font"
  case badgeFont = "badge-font"
  case notifySilenceEnabled = "notify-silence-enabled"
  case notifySilenceThreshold = "notify-silence-threshold"
  case boldColor = "bold-color"
  case boldColorSet = "bold-color-set"
}

// MARK: - Keybinding Keys

/// All keys defined in `com.gexperts.Tilix.Keybindings` schema.
/// Each rawValue is the exact key name from the gschema XML.
enum KeybindingKey: String, CaseIterable {
  case appNewWindow = "app-new-window"
  case appNewSession = "app-new-session"
  case appPreferences = "app-preferences"
  case appShortcuts = "app-shortcuts"

  // Session keys
  case sessionSynchronizeInput = "session-synchronize-input"
  case sessionClose = "session-close"
  case sessionName = "session-name"
  case sessionOpen = "session-open"
  case sessionSave = "session-save"
  case sessionSaveAs = "session-save-as"
  case sessionSwitchToTerminal0 = "session-switch-to-terminal-0"
  case sessionSwitchToTerminal1 = "session-switch-to-terminal-1"
  case sessionSwitchToTerminal2 = "session-switch-to-terminal-2"
  case sessionSwitchToTerminal3 = "session-switch-to-terminal-3"
  case sessionSwitchToTerminal4 = "session-switch-to-terminal-4"
  case sessionSwitchToTerminal5 = "session-switch-to-terminal-5"
  case sessionSwitchToTerminal6 = "session-switch-to-terminal-6"
  case sessionSwitchToTerminal7 = "session-switch-to-terminal-7"
  case sessionSwitchToTerminal8 = "session-switch-to-terminal-8"
  case sessionSwitchToTerminal9 = "session-switch-to-terminal-9"
  case sessionSwitchToTerminalUp = "session-switch-to-terminal-up"
  case sessionSwitchToTerminalDown = "session-switch-to-terminal-down"
  case sessionSwitchToTerminalLeft = "session-switch-to-terminal-left"
  case sessionSwitchToTerminalRight = "session-switch-to-terminal-right"
  case sessionResizeTerminalUp = "session-resize-terminal-up"
  case sessionResizeTerminalDown = "session-resize-terminal-down"
  case sessionResizeTerminalLeft = "session-resize-terminal-left"
  case sessionResizeTerminalRight = "session-resize-terminal-right"
  case sessionAddRight = "session-add-right"
  case sessionAddDown = "session-add-down"
  case sessionAddAuto = "session-add-auto"

  // Window keys
  case winViewSidebar = "win-view-sidebar"
  case winSwitchToSession0 = "win-switch-to-session-0"
  case winSwitchToSession1 = "win-switch-to-session-1"
  case winSwitchToSession2 = "win-switch-to-session-2"
  case winSwitchToSession3 = "win-switch-to-session-3"
  case winSwitchToSession4 = "win-switch-to-session-4"
  case winSwitchToSession5 = "win-switch-to-session-5"
  case winSwitchToSession6 = "win-switch-to-session-6"
  case winSwitchToSession7 = "win-switch-to-session-7"
  case winSwitchToSession8 = "win-switch-to-session-8"
  case winSwitchToSession9 = "win-switch-to-session-9"
  case winSwitchToNextSession = "win-switch-to-next-session"
  case winSwitchToPreviousSession = "win-switch-to-previous-session"
  case winReorderPreviousSession = "win-reorder-previous-session"
  case winReorderNextSession = "win-reorder-next-session"
  case winFullscreen = "win-fullscreen"

  // Terminal switching
  case sessionSwitchToNextTerminal = "session-switch-to-next-terminal"
  case sessionSwitchToPreviousTerminal = "session-switch-to-previous-terminal"

  // Terminal find/expand
  case terminalFind = "terminal-find"
  case terminalFindNext = "terminal-find-next"
  case terminalFindPrevious = "terminal-find-previous"
  case terminalLayout = "terminal-layout"

  // Terminal control
  case terminalClose = "terminal-close"
  case terminalMaximize = "terminal-maximize"
  case terminalProfilePreference = "terminal-profile-preference"
  case terminalReadOnly = "terminal-read-only"
  case terminalReset = "terminal-reset"
  case terminalResetAndClear = "terminal-reset-and-clear"

  // Terminal clipboard
  case terminalCopy = "terminal-copy"
  case terminalCopyAsHtml = "terminal-copy-as-html"
  case terminalPaste = "terminal-paste"
  case terminalPastePrimary = "terminal-paste-primary"
  case terminalAdvancedPaste = "terminal-advanced-paste"

  // Terminal selection
  case terminalSelectAll = "terminal-select-all"
  case terminalUnselectAll = "terminal-unselect-all"

  // Terminal zoom
  case terminalZoomIn = "terminal-zoom-in"
  case terminalZoomOut = "terminal-zoom-out"
  case terminalZoomNormal = "terminal-zoom-normal"

  // Terminal other
  case terminalSave = "terminal-save"
  case terminalInsertNumber = "terminal-insert-number"
  case terminalInsertPassword = "terminal-insert-password"
  case terminalTitleStyle = "terminal-title-style"
  case terminalSelectBookmark = "terminal-select-bookmark"
  case terminalAddBookmark = "terminal-add-bookmark"

  // Terminal scroll
  case terminalScrollUp = "terminal-scroll-up"
  case terminalScrollDown = "terminal-scroll-down"
  case terminalPageUp = "terminal-page-up"
  case terminalPageDown = "terminal-page-down"

  // Terminal monitoring
  case terminalMonitorSilence = "terminal-monitor-silence"
  case terminalSyncInputOverride = "terminal-sync-input-override"
  case terminalFileBrowser = "terminal-file-browser"

  // Prompt navigation
  case terminalNextPrompt = "terminal-next-prompt"
  case terminalPreviousPrompt = "terminal-previous-prompt"

  // Margin toggle
  case terminalToggleMargin = "terminal-toggle-margin"

  // Nautilus extension
  case nautilusOpen = "nautilus-open"
}

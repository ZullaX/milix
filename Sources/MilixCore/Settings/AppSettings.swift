// Port of: ../tilix/data/gsettings/com.gexperts.Tilix.gschema.xml
// License: MPL-2.0

import Foundation
import Combine
import os

// MARK: - Notification Name

extension Notification.Name {
    package static let tilixSettingsChanged = Notification.Name("tilixSettingsChanged")
}

// MARK: - AppSettings

/// Facade over UserDefaults for global Tilix settings.
/// Mirrors `com.gexperts.Tilix.Settings` gschema.
package final class AppSettings {
    package static let shared = AppSettings()

    private let logger = Logger(subsystem: "io.github.milix.Milix", category: "AppSettings")
    private let defaults: UserDefaults

    package init(defaults: UserDefaults? = nil) {
        if let defaults {
            self.defaults = defaults
        } else {
            self.defaults = UserDefaults(suiteName: Constants.applicationID) ?? .standard
        }
    }

    package static func importLegacyPreferences(defaults: UserDefaults = .standard,
                                               oldDomain: String = "com.gexperts.Tilix",
                                               newDomain: String = Constants.applicationID) {
        let migratedKey = "milix-imported-legacy-preferences"
        var current = defaults.persistentDomain(forName: newDomain) ?? [:]
        guard current[migratedKey] as? Bool != true else { return }
        let legacy = defaults.persistentDomain(forName: oldDomain) ?? [:]
        let keys = AppSettingKey.allCases.map(\.rawValue) + ["keybindings", "tilix.window-frame"]
        for key in keys where current[key] == nil { current[key] = legacy[key] }
        current[migratedKey] = true
        defaults.setPersistentDomain(current, forName: newDomain)
    }

    // MARK: - Key helpers

    private func key(for appKey: AppSettingKey) -> String {
        return appKey.rawValue
    }

    // MARK: - typed getters/setters

    // MARK: window-state

    package var windowState: Int {
        get { defaults.integer(forKey: key(for: .windowState)) }
        set { defaults.set(newValue, forKey: key(for: .windowState)); notify(.windowState) }
    }

    // MARK: window-save-state

    package var windowSaveState: Bool {
        get { defaults.bool(forKey: key(for: .windowSaveState)) }
        set { defaults.set(newValue, forKey: key(for: .windowSaveState)); notify(.windowSaveState) }
    }

    package var savedWindowFrame: String? {
        get { defaults.string(forKey: "tilix.window-frame") }
        set { defaults.set(newValue, forKey: "tilix.window-frame") }
    }

    // MARK: window-style

    package var windowStyle: WindowStyle {
        get {
            let raw = defaults.string(forKey: key(for: .windowStyle)) ?? "normal"
            return WindowStyle(rawValue: raw) ?? .normal
        }
        set { defaults.set(newValue.rawValue, forKey: key(for: .windowStyle)); notify(.windowStyle) }
    }

    // MARK: app-title

    package var appTitle: String {
        get { defaults.string(forKey: key(for: .appTitle)) ?? "${appName}: ${sessionName}" }
        set { defaults.set(newValue, forKey: key(for: .appTitle)); notify(.appTitle) }
    }

    // MARK: auto-hide-mouse

    package var autoHideMouse: Bool {
        get { defaults.bool(forKey: key(for: .autoHideMouse)) }
        set { defaults.set(newValue, forKey: key(for: .autoHideMouse)); notify(.autoHideMouse) }
    }

    // MARK: prompt-on-new-session

    package var promptOnNewSession: Bool {
        get { defaults.bool(forKey: key(for: .promptOnNewSession)) }
        set { defaults.set(newValue, forKey: key(for: .promptOnNewSession)); notify(.promptOnNewSession) }
    }

    // MARK: prompt-on-close

    package var promptOnClose: Bool {
        get { defaults.bool(forKey: key(for: .promptOnClose)) }
        set { defaults.set(newValue, forKey: key(for: .promptOnClose)); notify(.promptOnClose) }
    }

    // MARK: prompt-on-close-process

    package var promptOnCloseProcess: Bool {
        get { defaults.bool(forKey: key(for: .promptOnCloseProcess)) }
        set { defaults.set(newValue, forKey: key(for: .promptOnCloseProcess)); notify(.promptOnCloseProcess) }
    }

    // MARK: prompt-on-delete-profile

    package var promptOnDeleteProfile: Bool {
        get { defaults.bool(forKey: key(for: .promptOnDeleteProfile)) }
        set { defaults.set(newValue, forKey: key(for: .promptOnDeleteProfile)); notify(.promptOnDeleteProfile) }
    }

    // MARK: session-name

    package var sessionName: String {
        get { defaults.string(forKey: key(for: .sessionName)) ?? "${title}" }
        set { defaults.set(newValue, forKey: key(for: .sessionName)); notify(.sessionName) }
    }

    // MARK: enable-transparency

    package var enableTransparency: Bool {
        get { defaults.bool(forKey: key(for: .enableTransparency)) }
        set { defaults.set(newValue, forKey: key(for: .enableTransparency)); notify(.enableTransparency) }
    }

    // MARK: terminal-title-style

    package var terminalTitleStyle: TerminalTitle {
        get {
            let raw = defaults.string(forKey: key(for: .terminalTitleStyle)) ?? "normal"
            return TerminalTitle(rawValue: raw) ?? .normal
        }
        set { defaults.set(newValue.rawValue, forKey: key(for: .terminalTitleStyle)); notify(.terminalTitleStyle) }
    }

    // MARK: terminal-title-show-when-single

    package var terminalTitleShowWhenSingle: Bool {
        get { defaults.bool(forKey: key(for: .terminalTitleShowWhenSingle)) }
        set { defaults.set(newValue, forKey: key(for: .terminalTitleShowWhenSingle)); notify(.terminalTitleShowWhenSingle) }
    }

    // MARK: enable-wide-handle

    package var enableWideHandle: Bool {
        get { defaults.bool(forKey: key(for: .enableWideHandle)) }
        set { defaults.set(newValue, forKey: key(for: .enableWideHandle)); notify(.enableWideHandle) }
    }

    // MARK: close-with-last-session

    package var closeWithLastSession: Bool {
        get { defaults.bool(forKey: key(for: .closeWithLastSession)) }
        set { defaults.set(newValue, forKey: key(for: .closeWithLastSession)); notify(.closeWithLastSession) }
    }

    // MARK: use-overlay-scrollbar

    package var useOverlayScrollbar: Bool {
        get { defaults.bool(forKey: key(for: .useOverlayScrollbar)) }
        set { defaults.set(newValue, forKey: key(for: .useOverlayScrollbar)); notify(.useOverlayScrollbar) }
    }

    package var interfaceLanguage: String {
        get { defaults.string(forKey: key(for: .interfaceLanguage)) ?? "en" }
        set { defaults.set(newValue, forKey: key(for: .interfaceLanguage)); notify(.interfaceLanguage) }
    }

    // MARK: theme-variant

    package var themeVariant: ThemeVariant {
        get {
            let raw = defaults.string(forKey: key(for: .themeVariant)) ?? "system"
            return ThemeVariant(rawValue: raw) ?? .system
        }
        set { defaults.set(newValue.rawValue, forKey: key(for: .themeVariant)); notify(.themeVariant) }
    }

    // MARK: new-instance-mode

    package var newInstanceMode: NewInstanceMode {
        get {
            let raw = defaults.string(forKey: key(for: .newInstanceMode)) ?? "new-window"
            return NewInstanceMode(rawValue: raw) ?? .newWindow
        }
        set { defaults.set(newValue.rawValue, forKey: key(for: .newInstanceMode)); notify(.newInstanceMode) }
    }

    // MARK: notify-on-process-complete

    package var notifyOnProcessComplete: Bool {
        get { defaults.bool(forKey: key(for: .notifyOnProcessComplete)) }
        set { defaults.set(newValue, forKey: key(for: .notifyOnProcessComplete)); notify(.notifyOnProcessComplete) }
    }

    // MARK: menu-accelerator-enabled

    package var menuAcceleratorEnabled: Bool {
        get { defaults.bool(forKey: key(for: .menuAcceleratorEnabled)) }
        set { defaults.set(newValue, forKey: key(for: .menuAcceleratorEnabled)); notify(.menuAcceleratorEnabled) }
    }

    // MARK: middle-click-close

    package var middleClickClose: Bool {
        get { defaults.bool(forKey: key(for: .middleClickClose)) }
        set { defaults.set(newValue, forKey: key(for: .middleClickClose)); notify(.middleClickClose) }
    }

    // MARK: control-scroll-zoom

    package var controlScrollZoom: Bool {
        get { defaults.bool(forKey: key(for: .controlScrollZoom)) }
        set { defaults.set(newValue, forKey: key(for: .controlScrollZoom)); notify(.controlScrollZoom) }
    }

    // MARK: accelerators-enabled

    package var acceleratorsEnabled: Bool {
        get { defaults.bool(forKey: key(for: .acceleratorsEnabled)) }
        set { defaults.set(newValue, forKey: key(for: .acceleratorsEnabled)); notify(.acceleratorsEnabled) }
    }

    // MARK: unsafe-paste-alert

    package var unsafePasteAlert: Bool {
        get { defaults.bool(forKey: key(for: .unsafePasteAlert)) }
        set { defaults.set(newValue, forKey: key(for: .unsafePasteAlert)); notify(.unsafePasteAlert) }
    }

    // MARK: paste-strip-first-char

    package var pasteStripFirstChar: Bool {
        get { defaults.bool(forKey: key(for: .pasteStripFirstChar)) }
        set { defaults.set(newValue, forKey: key(for: .pasteStripFirstChar)); notify(.pasteStripFirstChar) }
    }

    // MARK: paste-strip-trailing-whitespace

    package var pasteStripTrailingWhitespace: Bool {
        get { defaults.bool(forKey: key(for: .pasteStripTrailingWhitespace)) }
        set { defaults.set(newValue, forKey: key(for: .pasteStripTrailingWhitespace)); notify(.pasteStripTrailingWhitespace) }
    }

    // MARK: paste-advanced-default

    package var pasteAdvancedDefault: Bool {
        get { defaults.bool(forKey: key(for: .pasteAdvancedDefault)) }
        set { defaults.set(newValue, forKey: key(for: .pasteAdvancedDefault)); notify(.pasteAdvancedDefault) }
    }

    // MARK: copy-on-select

    package var copyOnSelect: Bool {
        get { defaults.bool(forKey: key(for: .copyOnSelect)) }
        set { defaults.set(newValue, forKey: key(for: .copyOnSelect)); notify(.copyOnSelect) }
    }

    // MARK: search-default-match-case

    package var searchDefaultMatchCase: Bool {
        get { defaults.bool(forKey: key(for: .searchDefaultMatchCase)) }
        set { defaults.set(newValue, forKey: key(for: .searchDefaultMatchCase)); notify(.searchDefaultMatchCase) }
    }

    // MARK: search-default-match-entire-word

    package var searchDefaultMatchEntireWord: Bool {
        get { defaults.bool(forKey: key(for: .searchDefaultMatchEntireWord)) }
        set { defaults.set(newValue, forKey: key(for: .searchDefaultMatchEntireWord)); notify(.searchDefaultMatchEntireWord) }
    }

    // MARK: search-default-match-as-regex

    package var searchDefaultMatchAsRegex: Bool {
        get { defaults.bool(forKey: key(for: .searchDefaultMatchAsRegex)) }
        set { defaults.set(newValue, forKey: key(for: .searchDefaultMatchAsRegex)); notify(.searchDefaultMatchAsRegex) }
    }

    // MARK: always-use-regex-in-search

    package var alwaysUseRegexInSearch: Bool {
        get { defaults.bool(forKey: key(for: .alwaysUseRegexInSearch)) }
        set { defaults.set(newValue, forKey: key(for: .alwaysUseRegexInSearch)); notify(.alwaysUseRegexInSearch) }
    }

    // MARK: search-default-wrap-around

    package var searchDefaultWrapAround: Bool {
        get { defaults.bool(forKey: key(for: .searchDefaultWrapAround)) }
        set { defaults.set(newValue, forKey: key(for: .searchDefaultWrapAround)); notify(.searchDefaultWrapAround) }
    }

    // MARK: encodings

    package var encodings: [String] {
        get { defaults.array(forKey: key(for: .encodings)) as? [String] ?? ["UTF-8"] }
        set { defaults.set(newValue, forKey: key(for: .encodings)); notify(.encodings) }
    }

    // MARK: warn-vte-config-issue

    package var warnVteConfigIssue: Bool {
        get { defaults.bool(forKey: key(for: .warnVteConfigIssue)) }
        set { defaults.set(newValue, forKey: key(for: .warnVteConfigIssue)); notify(.warnVteConfigIssue) }
    }

    // MARK: focus-follow-mouse

    package var focusFollowMouse: Bool {
        get { defaults.bool(forKey: key(for: .focusFollowMouse)) }
        set { defaults.set(newValue, forKey: key(for: .focusFollowMouse)); notify(.focusFollowMouse) }
    }

    // MARK: background-image

    package var backgroundImage: String {
        get { defaults.string(forKey: key(for: .backgroundImage)) ?? "" }
        set { defaults.set(newValue, forKey: key(for: .backgroundImage)); notify(.backgroundImage) }
    }

    // MARK: background-image-mode

    package var backgroundImageMode: BackgroundImageMode {
        get {
            let raw = defaults.string(forKey: key(for: .backgroundImageMode)) ?? "scale"
            return BackgroundImageMode(rawValue: raw) ?? .scale
        }
        set { defaults.set(newValue.rawValue, forKey: key(for: .backgroundImageMode)); notify(.backgroundImageMode) }
    }

    // MARK: background-image-scale

    package var backgroundImageScale: BackgroundImageScale {
        get {
            let raw = defaults.string(forKey: key(for: .backgroundImageScale)) ?? "bilinear"
            return BackgroundImageScale(rawValue: raw) ?? .bilinear
        }
        set { defaults.set(newValue.rawValue, forKey: key(for: .backgroundImageScale)); notify(.backgroundImageScale) }
    }

    // MARK: password-include-return

    package var passwordIncludeReturn: Bool {
        get { defaults.bool(forKey: key(for: .passwordIncludeReturn)) }
        set { defaults.set(newValue, forKey: key(for: .passwordIncludeReturn)); notify(.passwordIncludeReturn) }
    }

    // MARK: bookmark-include-return

    package var bookmarkIncludeReturn: Bool {
        get { defaults.bool(forKey: key(for: .bookmarkIncludeReturn)) }
        set { defaults.set(newValue, forKey: key(for: .bookmarkIncludeReturn)); notify(.bookmarkIncludeReturn) }
    }

    // MARK: sidebar-on-right

    package var sidebarOnRight: Bool {
        get { defaults.bool(forKey: key(for: .sidebarOnRight)) }
        set { defaults.set(newValue, forKey: key(for: .sidebarOnRight)); notify(.sidebarOnRight) }
    }

    // MARK: quake-height-percent

    package var quakeGlobalHotkey: String {
        get { defaults.string(forKey: AppSettingKey.quakeGlobalHotkey.rawValue) ?? "<Ctrl>grave" }
        set { defaults.set(newValue, forKey: AppSettingKey.quakeGlobalHotkey.rawValue); notify(.quakeGlobalHotkey) }
    }

    package var quakeHotkeyError: String? {
        didSet { if oldValue != quakeHotkeyError { notify(.quakeHotkeyStatus) } }
    }

    package var quakeHeightPercent: Int {
        get { defaults.integer(forKey: key(for: .quakeHeightPercent)) }
        set { defaults.set(newValue, forKey: key(for: .quakeHeightPercent)); notify(.quakeHeightPercent) }
    }

    // MARK: quake-width-percent

    package var quakeWidthPercent: Int {
        get { defaults.integer(forKey: key(for: .quakeWidthPercent)) }
        set { defaults.set(newValue, forKey: key(for: .quakeWidthPercent)); notify(.quakeWidthPercent) }
    }

    // MARK: quake-active-monitor

    package var quakeActiveMonitor: Bool {
        get { defaults.bool(forKey: key(for: .quakeActiveMonitor)) }
        set { defaults.set(newValue, forKey: key(for: .quakeActiveMonitor)); notify(.quakeActiveMonitor) }
    }

    // MARK: quake-specific-monitor

    package var quakeSpecificMonitor: Int {
        get { defaults.integer(forKey: key(for: .quakeSpecificMonitor)) }
        set { defaults.set(newValue, forKey: key(for: .quakeSpecificMonitor)); notify(.quakeSpecificMonitor) }
    }

    // MARK: quake-show-on-all-workspaces

    package var quakeShowOnAllWorkspaces: Bool {
        get { defaults.bool(forKey: key(for: .quakeShowOnAllWorkspaces)) }
        set { defaults.set(newValue, forKey: key(for: .quakeShowOnAllWorkspaces)); notify(.quakeShowOnAllWorkspaces) }
    }

    // MARK: quake-hide-lose-focus

    package var quakeDisableAnimation: Bool {
        get { defaults.bool(forKey: "quake-disable-animation") }
        set { defaults.set(newValue, forKey: "quake-disable-animation"); notify(.quakeDisableAnimation) }
    }

    package var quakeHideLoseFocus: Bool {
        get { defaults.bool(forKey: key(for: .quakeHideLoseFocus)) }
        set { defaults.set(newValue, forKey: key(for: .quakeHideLoseFocus)); notify(.quakeHideLoseFocus) }
    }

    // MARK: quake-hide-lose-focus-delay

    package var quakeHideLoseFocusDelay: Int {
        get { defaults.integer(forKey: key(for: .quakeHideLoseFocusDelay)) }
        set { defaults.set(newValue, forKey: key(for: .quakeHideLoseFocusDelay)); notify(.quakeHideLoseFocusDelay) }
    }

    // MARK: quake-alignment

    package var quakeAlignment: Alignment {
        get {
            let raw = defaults.string(forKey: key(for: .quakeAlignment)) ?? "center"
            return Alignment(rawValue: raw) ?? .center
        }
        set { defaults.set(newValue.rawValue, forKey: key(for: .quakeAlignment)); notify(.quakeAlignment) }
    }

    // MARK: quake-hide-headerbar

    package var quakeHideHeaderbar: Bool {
        get { defaults.bool(forKey: key(for: .quakeHideHeaderbar)) }
        set { defaults.set(newValue, forKey: key(for: .quakeHideHeaderbar)); notify(.quakeHideHeaderbar) }
    }

    // MARK: quake-tab-position

    package var quakeTabPosition: Position {
        get {
            let raw = defaults.string(forKey: key(for: .quakeTabPosition)) ?? "top"
            return Position(rawValue: raw) ?? .top
        }
        set { defaults.set(newValue.rawValue, forKey: key(for: .quakeTabPosition)); notify(.quakeTabPosition) }
    }

    // MARK: quake-keep-on-top

    package var quakeKeepOnTop: Bool {
        get { defaults.bool(forKey: key(for: .quakeKeepOnTop)) }
        set { defaults.set(newValue, forKey: key(for: .quakeKeepOnTop)); notify(.quakeKeepOnTop) }
    }

    // MARK: quake-window-position

    package var quakeWindowPosition: QuakePosition {
        get {
            let raw = defaults.string(forKey: key(for: .quakeWindowPosition)) ?? "top"
            return QuakePosition(rawValue: raw) ?? .top
        }
        set { defaults.set(newValue.rawValue, forKey: key(for: .quakeWindowPosition)); notify(.quakeWindowPosition) }
    }

    // MARK: advanced-paste-replace-tabs

    package var advancedPasteReplaceTabs: Bool {
        get { defaults.bool(forKey: key(for: .advancedPasteReplaceTabs)) }
        set { defaults.set(newValue, forKey: key(for: .advancedPasteReplaceTabs)); notify(.advancedPasteReplaceTabs) }
    }

    // MARK: advanced-paste-space-count

    package var advancedPasteSpaceCount: Int {
        get { defaults.integer(forKey: key(for: .advancedPasteSpaceCount)) }
        set { defaults.set(newValue, forKey: key(for: .advancedPasteSpaceCount)); notify(.advancedPasteSpaceCount) }
    }

    // MARK: advanced-paste-replace-crlf

    package var advancedPasteReplaceCrlf: Bool {
        get { defaults.bool(forKey: key(for: .advancedPasteReplaceCrlf)) }
        set { defaults.set(newValue, forKey: key(for: .advancedPasteReplaceCrlf)); notify(.advancedPasteReplaceCrlf) }
    }

    // MARK: recent-session-files

    package var recentSessionFiles: [String] {
        get { defaults.array(forKey: key(for: .recentSessionFiles)) as? [String] ?? [] }
        set { defaults.set(newValue, forKey: key(for: .recentSessionFiles)); notify(.recentSessionFiles) }
    }

    // MARK: set-proxy-env

    package var setProxyEnv: Bool {
        get { defaults.bool(forKey: key(for: .setProxyEnv)) }
        set { defaults.set(newValue, forKey: key(for: .setProxyEnv)); notify(.setProxyEnv) }
    }

    // MARK: control-click-titlebar

    package var controlClickTitlebar: Bool {
        get { defaults.bool(forKey: key(for: .controlClickTitlebar)) }
        set { defaults.set(newValue, forKey: key(for: .controlClickTitlebar)); notify(.controlClickTitlebar) }
    }

    // MARK: process-monitor

    package var processMonitor: Bool {
        get { defaults.bool(forKey: key(for: .processMonitor)) }
        set { defaults.set(newValue, forKey: key(for: .processMonitor)); notify(.processMonitor) }
    }

    // MARK: custom-hyperlinks

    package var customHyperlinks: [String] {
        get { defaults.array(forKey: key(for: .customHyperlinks)) as? [String] ?? [] }
        set { defaults.set(newValue, forKey: key(for: .customHyperlinks)); notify(.customHyperlinks) }
    }

    // MARK: triggers

    package var triggers: [String] {
        get { defaults.array(forKey: key(for: .triggers)) as? [String] ?? [] }
        set { defaults.set(newValue, forKey: key(for: .triggers)); notify(.triggers) }
    }

    // MARK: triggers-lines

    package var triggersLines: Int {
        get { defaults.integer(forKey: key(for: .triggersLines)) }
        set { defaults.set(newValue, forKey: key(for: .triggersLines)); notify(.triggersLines) }
    }

    // MARK: trigger-unlimit-lines

    package var triggerUnlimitLines: Bool {
        get { defaults.bool(forKey: key(for: .triggerUnlimitLines)) }
        set { defaults.set(newValue, forKey: key(for: .triggerUnlimitLines)); notify(.triggerUnlimitLines) }
    }

    // MARK: use-tabs

    package var useTabs: Bool {
        get { defaults.bool(forKey: key(for: .useTabs)) }
        set { defaults.set(newValue, forKey: key(for: .useTabs)); notify(.useTabs) }
    }

    // MARK: tab-position

    package var tabPosition: Position {
        get {
            let raw = defaults.string(forKey: key(for: .tabPosition)) ?? "top"
            return Position(rawValue: raw) ?? .top
        }
        set { defaults.set(newValue.rawValue, forKey: key(for: .tabPosition)); notify(.tabPosition) }
    }

    // MARK: - NotificationCenter publisher

    /// Publishes `.tilixSettingsChanged` with userInfo ["key": keyName] whenever a setting changes.
    var changePublisher: AnyPublisher<AppSettingKey, Never> {
        NotificationCenter.default
            .publisher(for: .tilixSettingsChanged)
            .compactMap { notification -> AppSettingKey? in
                guard let keyString = notification.userInfo?["key"] as? String else { return nil }
                return AppSettingKey(rawValue: keyString)
            }
            .eraseToAnyPublisher()
    }

    // MARK: - registerDefaults

    /// Registers default values from gschema `com.gexperts.Tilix.Settings` into UserDefaults.
    package func registerDefaults() {
        let defaultsDict: [String: Any] = [
            // window-state: Int
            key(for: .windowState): 0,
            // window-save-state: Bool
            key(for: .windowSaveState): false,
            // window-style: 'normal'
            key(for: .windowStyle): "normal",
            // app-title: '${appName}: ${sessionName}'
            key(for: .appTitle): "${appName}: ${sessionName}",
            // auto-hide-mouse: Bool
            key(for: .autoHideMouse): false,
            // prompt-on-new-session: Bool
            key(for: .promptOnNewSession): false,
            // prompt-on-close: Bool
            key(for: .promptOnClose): true,
            // prompt-on-close-process: Bool
            key(for: .promptOnCloseProcess): true,
            // prompt-on-delete-profile: Bool
            key(for: .promptOnDeleteProfile): true,
            // session-name: '${title}'
            key(for: .sessionName): "${title}",
            // enable-transparency: Bool
            key(for: .enableTransparency): true,
            // terminal-title-style: 'normal'
            key(for: .terminalTitleStyle): "normal",
            // terminal-title-show-when-single: Bool
            key(for: .terminalTitleShowWhenSingle): true,
            // enable-wide-handle: Bool
            key(for: .enableWideHandle): false,
            // close-with-last-session: Bool
            key(for: .closeWithLastSession): true,
            // use-overlay-scrollbar: Bool
            key(for: .useOverlayScrollbar): true,
            // theme-variant: 'system'
            key(for: .themeVariant): "system",
            // new-instance-mode: 'new-window'
            key(for: .newInstanceMode): "new-window",
            // notify-on-process-complete: Bool
            key(for: .notifyOnProcessComplete): true,
            // menu-accelerator-enabled: Bool
            key(for: .menuAcceleratorEnabled): false,
            // middle-click-close: Bool
            key(for: .middleClickClose): false,
            // control-scroll-zoom: Bool
            key(for: .controlScrollZoom): false,
            // accelerators-enabled: Bool
            key(for: .acceleratorsEnabled): true,
            // unsafe-paste-alert: Bool
            key(for: .unsafePasteAlert): true,
            // paste-strip-first-char: Bool
            key(for: .pasteStripFirstChar): false,
            // paste-strip-trailing-whitespace: Bool
            key(for: .pasteStripTrailingWhitespace): false,
            // paste-advanced-default: Bool
            key(for: .pasteAdvancedDefault): false,
            // copy-on-select: Bool
            key(for: .copyOnSelect): false,
            // search-default-match-case: Bool
            key(for: .searchDefaultMatchCase): false,
            // search-default-match-entire-word: Bool
            key(for: .searchDefaultMatchEntireWord): false,
            // search-default-match-as-regex: Bool
            key(for: .searchDefaultMatchAsRegex): false,
            // always-use-regex-in-search: Bool
            key(for: .alwaysUseRegexInSearch): false,
            // search-default-wrap-around: Bool
            key(for: .searchDefaultWrapAround): true,
            // encodings: ["UTF-8"]
            key(for: .encodings): ["UTF-8"],
            // warn-vte-config-issue: Bool
            key(for: .warnVteConfigIssue): true,
            // focus-follow-mouse: Bool
            key(for: .focusFollowMouse): false,
            // background-image: ''
            key(for: .backgroundImage): "",
            // background-image-mode: 'scale'
            key(for: .backgroundImageMode): "scale",
            // background-image-scale: 'bilinear'
            key(for: .backgroundImageScale): "bilinear",
            // password-include-return: Bool
            key(for: .passwordIncludeReturn): true,
            // bookmark-include-return: Bool
            key(for: .bookmarkIncludeReturn): true,
            // sidebar-on-right: Bool
            key(for: .sidebarOnRight): false,
            // quake-height-percent: 40
            key(for: .quakeHeightPercent): 40,
            // quake-width-percent: 100
            key(for: .quakeWidthPercent): 100,
            // quake-active-monitor: Bool
            key(for: .quakeActiveMonitor): true,
            // quake-specific-monitor: 0
            key(for: .quakeSpecificMonitor): 0,
            // quake-show-on-all-workspaces: Bool
            key(for: .quakeShowOnAllWorkspaces): true,
            // quake-hide-lose-focus: Bool
            key(for: .quakeHideLoseFocus): false,
            // quake-hide-lose-focus-delay: 150
            key(for: .quakeHideLoseFocusDelay): 150,
            // quake-alignment: 'center'
            key(for: .quakeAlignment): "center",
            // quake-hide-headerbar: Bool
            key(for: .quakeHideHeaderbar): false,
            // quake-tab-position: 'top'
            key(for: .quakeTabPosition): "top",
            // quake-keep-on-top: Bool
            key(for: .quakeKeepOnTop): true,
            // quake-window-position: 'top'
            key(for: .quakeWindowPosition): "top",
            // advanced-paste-replace-tabs: Bool
            key(for: .advancedPasteReplaceTabs): false,
            // advanced-paste-space-count: 4
            key(for: .advancedPasteSpaceCount): 4,
            // advanced-paste-replace-crlf: Bool
            key(for: .advancedPasteReplaceCrlf): false,
            // recent-session-files: []
            key(for: .recentSessionFiles): [] as [String],
            // set-proxy-env: Bool
            key(for: .setProxyEnv): true,
            // control-click-titlebar: Bool
            key(for: .controlClickTitlebar): false,
            // process-monitor: Bool
            key(for: .processMonitor): false,
            // custom-hyperlinks: []
            key(for: .customHyperlinks): [] as [String],
            // triggers: []
            key(for: .triggers): [] as [String],
            // triggers-lines: 256
            key(for: .triggersLines): 256,
            // trigger-unlimit-lines: Bool
            key(for: .triggerUnlimitLines): false,
            // use-tabs: Bool
            key(for: .useTabs): false,
            // tab-position: 'top'
            key(for: .tabPosition): "top",
        ]
        self.defaults.register(defaults: defaultsDict)
    }

    // MARK: - Private helpers

    private func notify(_ key: AppSettingKey) {
        NotificationCenter.default.post(
            name: .tilixSettingsChanged,
            object: self,
            userInfo: ["key": key.rawValue]
        )
    }
}

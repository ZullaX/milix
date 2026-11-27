// Port of: ../tilix/source/gx/tilix/constants.d
// License: MPL-2.0

import Foundation

// MARK: - Application Constants (M01 port)

package enum Constants {
    package static let applicationID = "io.github.milix.Milix"
    package static let applicationName = "Milix"
    package static let applicationVersion = "0.1.0-macOS.1"
    package static let applicationAuthor = "ZullaX"
    static let configFolderName = "tilix"
    static let applicationSupportSubpath = "Tilix" // Preserve data from prerelease macOS builds.
}

// MARK: - Title Variables (M02 port — from constants.d VAR_*)

/// Terminal title variables from `VARIABLE_TERMINAL_*` in Linux constants.d.
enum TerminalTitleVariable: String, CaseIterable {
    case title = "title"
    case iconTitle = "iconTitle"
    case id = "id"
    case directory = "directory"
    case columns = "columns"
    case rows = "rows"
    case hostname = "hostname"
    case username = "username"
    case process = "process"
    case statusReadonly = "status.readonly"
    case statusSilence = "status.silence"
    case statusInputSync = "status.input-sync"
}

/// Session-level title variables from `VARIABLE_TERMINAL_COUNT`, `VARIABLE_TERMINAL_NUMBER`, `VARIABLE_ACTIVE_TERMINAL_TITLE`.
enum SessionTitleVariable: String, CaseIterable {
    case terminalCount = "terminalCount"
    case terminalNumber = "terminalNumber"
    case activeTerminalTitle = "activeTerminalTitle"
}

/// Window-level title variables from `VARIABLE_APP_NAME`, `VARIABLE_SESSION_NAME`, etc.
enum WindowTitleVariable: String, CaseIterable {
    case appName = "appName"
    case sessionName = "sessionName"
    case sessionNumber = "sessionNumber"
    case sessionCount = "sessionCount"
}

/// All known title variable keys (union of terminal + session + window).
enum AllTitleVariable: String, CaseIterable {
    case title = "title"
    case iconTitle = "iconTitle"
    case id = "id"
    case directory = "directory"
    case columns = "columns"
    case rows = "rows"
    case hostname = "hostname"
    case username = "username"
    case process = "process"
    case statusReadonly = "status.readonly"
    case statusSilence = "status.silence"
    case statusInputSync = "status.input-sync"
    case terminalCount = "terminalCount"
    case terminalNumber = "terminalNumber"
    case activeTerminalTitle = "activeTerminalTitle"
    case appName = "appName"
    case sessionName = "sessionName"
    case sessionNumber = "sessionNumber"
    case sessionCount = "sessionCount"
}

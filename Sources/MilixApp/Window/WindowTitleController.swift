import Foundation
import MilixCore

enum WindowTitleController {
    static func sessionName(_ session: SessionController, settings: AppSettings) -> String {
        let template = session.name.isEmpty ? settings.sessionName : session.name
        return TitleFormatter.expand(template, values: terminalValues(session))
    }

    static func windowTitle(_ session: SessionController?, settings: AppSettings, template: String? = nil,
                            sessionIndex: Int? = nil, sessionCount: Int = 0) -> String {
        guard let session else { return "Milix" }
        var values = terminalValues(session)
        values["sessionName"] = sessionName(session, settings: settings)
        values["sessionNumber"] = String((sessionIndex ?? 0) + 1)
        values["sessionCount"] = String(sessionCount)
        return TitleFormatter.expand(template ?? settings.appTitle, values: values)
    }

    private static func terminalValues(_ session: SessionController) -> [String: String] {
        let terminal = session.activeTerminal
        var values = terminal?.titleVariables ?? ["appName": "Milix", "title": "Terminal"]
        values["terminalCount"] = String(session.terminalUUIDs().count)
        values["terminalNumber"] = String(terminal?.terminalID ?? 0)
        values["activeTerminalTitle"] = terminal?.terminalTitle ?? "Terminal"
        return values
    }
}

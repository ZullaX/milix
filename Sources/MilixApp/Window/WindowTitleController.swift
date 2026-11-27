import Foundation
import MilixCore

enum WindowTitleController {
    static func sessionName(_ session: SessionController, settings: AppSettings) -> String {
        let template = session.name.isEmpty ? settings.sessionName : session.name
        return TitleFormatter.expand(template, values: terminalValues(session))
    }

    static func windowTitle(_ session: SessionController?, settings: AppSettings) -> String {
        guard let session else { return "Milix" }
        var values = terminalValues(session)
        values["sessionName"] = sessionName(session, settings: settings)
        return TitleFormatter.expand(settings.appTitle, values: values)
    }

    private static func terminalValues(_ session: SessionController) -> [String: String] {
        let terminal = session.activeTerminal
        let location = terminal?.reportedLocation
        return ["appName": "Milix", "title": terminal?.terminalTitle ?? "Terminal",
                "directory": location?.directory ?? "",
                "hostname": location?.hostname ?? LocalHost.name,
                "username": location?.username ?? NSUserName()]
    }
}

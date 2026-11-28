import AppKit
import UserNotifications

struct TerminalNotificationTarget: Equatable {
    let terminalUUID: String
    let sessionUUID: String

    var userInfo: [AnyHashable: Any] {
        ["terminalUUID": terminalUUID, "sessionUUID": sessionUUID]
    }

    init(terminalUUID: String, sessionUUID: String) {
        self.terminalUUID = terminalUUID
        self.sessionUUID = sessionUUID
    }

    init?(userInfo: [AnyHashable: Any]) {
        guard let terminalUUID = userInfo["terminalUUID"] as? String, !terminalUUID.isEmpty,
              let sessionUUID = userInfo["sessionUUID"] as? String, !sessionUUID.isEmpty else { return nil }
        self.init(terminalUUID: terminalUUID, sessionUUID: sessionUUID)
    }
}

final class UserNotificationsGateway: NSObject, UNUserNotificationCenterDelegate {
    static let shared = UserNotificationsGateway()
    var onActivate: ((TerminalNotificationTarget) -> Void)?

    func installResponseHandler() {
        guard Bundle.main.bundleIdentifier != nil, Bundle.main.bundleURL.pathExtension == "app" else { return }
        UNUserNotificationCenter.current().delegate = self
    }

    func post(identifier: String, title: String, body: String, target: TerminalNotificationTarget? = nil,
              completion: ((Bool) -> Void)? = nil) {
        guard Bundle.main.bundleIdentifier != nil, Bundle.main.bundleURL.pathExtension == "app" else {
            completion?(false)
            return
        }
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.requestAuthorization(options: [.alert, .sound]) { [weak self] allowed, _ in
            guard allowed else {
                if let completion { DispatchQueue.main.async { completion(false) } }
                return
            }
            self?.submit(identifier: identifier, title: title, body: body, target: target, center: center, completion: completion)
        }
    }

    private func submit(identifier: String, title: String, body: String, target: TerminalNotificationTarget?, center: UNUserNotificationCenter,
                        completion: ((Bool) -> Void)?) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        if let target { content.userInfo = target.userInfo }
        center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: nil)) { error in
            if let completion { DispatchQueue.main.async { completion(error == nil) } }
        }
    }

    func handleResponse(actionIdentifier: String, userInfo: [AnyHashable: Any]) {
        guard actionIdentifier == UNNotificationDefaultActionIdentifier,
              let target = TerminalNotificationTarget(userInfo: userInfo) else { return }
        onActivate?(target)
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        DispatchQueue.main.async {
            self.handleResponse(actionIdentifier: response.actionIdentifier,
                                userInfo: response.notification.request.content.userInfo)
            completionHandler()
        }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }
}

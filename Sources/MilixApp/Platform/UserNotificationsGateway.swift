import AppKit
import UserNotifications

final class UserNotificationsGateway: NSObject, UNUserNotificationCenterDelegate {
    static let shared = UserNotificationsGateway()
    func post(identifier: String, title: String, body: String, completion: ((Bool) -> Void)? = nil) {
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
            self?.submit(identifier: identifier, title: title, body: body, center: center, completion: completion)
        }
    }

    private func submit(identifier: String, title: String, body: String, center: UNUserNotificationCenter,
                        completion: ((Bool) -> Void)?) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: nil)) { error in
            if let completion { DispatchQueue.main.async { completion(error == nil) } }
        }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }
}

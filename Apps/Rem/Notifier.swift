import Foundation
import UserNotifications

/// Shows short messages as system notifications (banners), not as alerts.
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Notifier()

    private var center: UNUserNotificationCenter { .current() }

    /// Makes Rem the delegate, so that banners show also when Rem is the active app.
    func start() {
        center.delegate = self
    }

    /// Shows a banner. macOS asks for permission the first time. With no permission, nothing shows.
    func post(title: String, body: String) {
        let center = center
        Task {
            guard (try? await center.requestAuthorization(options: [.alert])) == true else { return }
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            try? await center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification) async
        -> UNNotificationPresentationOptions {
        [.banner]
    }
}

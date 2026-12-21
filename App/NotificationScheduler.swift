import Foundation
import UserNotifications

/// Local notifications only: these work in sideloaded, unsigned-then-resigned apps
/// because they don't need the push entitlement.
enum NotificationScheduler {
    struct Reminder: Sendable {
        let id: String
        let components: DateComponents
        let title: String
        let body: String
    }

    static let prefix = "lifthouse."
    static let restId = "lifthouse.rest"

    static func requestAuthorization(_ completion: @escaping (Bool) -> Void) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            DispatchQueue.main.async { completion(granted) }
        }
    }

    /// Replaces every scheduled reminder with `reminders` (iOS keeps at most 64 pending).
    static func replaceScheduled(with reminders: [Reminder]) {
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { pending in
            let ours = pending.map { $0.identifier }.filter { $0.hasPrefix(prefix) && $0 != restId }
            center.removePendingNotificationRequests(withIdentifiers: ours)
            for reminder in reminders.prefix(60) {
                let content = UNMutableNotificationContent()
                content.title = reminder.title
                content.body = reminder.body
                content.sound = .default
                let trigger = UNCalendarNotificationTrigger(dateMatching: reminder.components, repeats: false)
                center.add(UNNotificationRequest(identifier: reminder.id, content: content, trigger: trigger))
            }
        }
    }

    /// Fires when a rest period ends while the app is in the background.
    static func scheduleRestEnd(after seconds: Int) {
        let content = UNMutableNotificationContent()
        content.title = "Rest's up"
        content.body = "Next set when you're ready."
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(max(1, seconds)), repeats: false)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: restId, content: content, trigger: trigger))
    }

    static func cancelRestEnd() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [restId])
    }
}

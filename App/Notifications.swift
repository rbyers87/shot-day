import Foundation
import UserNotifications

/// Shows reminders as banners even while the app is open.
final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }
}

enum Reminders {
    static let discreetKey = "discreetReminders"

    static func requestAccess() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    static func isDenied() async -> Bool {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        return settings.authorizationStatus == .denied
    }

    /// Replaces every pending reminder with ones matching the current schedule.
    static func sync(_ medications: [Medication]) {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        for medication in medications where medication.isConfigured && medication.remindersOn {
            for request in requests(for: medication) {
                center.add(request)
            }
        }
    }

    private static func requests(for medication: Medication) -> [UNNotificationRequest] {
        let calendar = Calendar.current
        let now = Date()
        let discreet = UserDefaults.standard.bool(forKey: discreetKey)
        let name = discreet ? "Your dose" : medication.name
        let detail = discreet ? "Open ShotDay for details." : "\(medication.doseLabel). Log it in ShotDay once it's done."
        let due = medication.nextDue
        var result: [UNNotificationRequest] = []

        if medication.remindDayBefore,
           let dayBefore = calendar.date(byAdding: .day, value: -1, to: due),
           dayBefore > now {
            result.append(request(id: "\(medication.id)-before", title: "\(name) is due tomorrow", body: detail, date: dayBefore))
        }

        if due > now {
            result.append(request(id: "\(medication.id)-due", title: "\(name) is due today", body: detail, date: due))
        }

        if medication.remindUntilLogged {
            let firstNudge = max(due, now)
            var added = 0
            var offset = 0
            while added < 5 && offset < 8 {
                if let day = calendar.date(byAdding: .day, value: offset, to: firstNudge) {
                    let nudge = medication.atReminderTime(day)
                    if nudge > now && nudge > due {
                        result.append(request(id: "\(medication.id)-late-\(added)", title: "\(name) hasn't been logged", body: detail, date: nudge))
                        added += 1
                    }
                }
                offset += 1
            }
        }
        return result
    }

    private static func request(id: String, title: String, body: String, date: Date) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
        return UNNotificationRequest(identifier: id, content: content, trigger: trigger)
    }
}

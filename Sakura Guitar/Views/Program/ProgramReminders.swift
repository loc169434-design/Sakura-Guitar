import Foundation
import UserNotifications

enum ProgramReminders {
    private static let idPrefix = "guitar.program."

    static func sync(plan: ProgramPlan?) {
        let center = UNUserNotificationCenter.current()
        let ids = (1...7).map { "\(idPrefix)\($0)" }
        center.removePendingNotificationRequests(withIdentifiers: ids)

        guard let plan,
              let minutes = plan.reminderMinutes,
              (0..<1440).contains(minutes),
              plan.dayIndex(on: .now) != nil else { return }

        let weekdays = plan.weekdays
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let hour = minutes / 60
            let minute = minutes % 60
            for weekday in weekdays {
                let content = UNMutableNotificationContent()
                content.title = "Sakura Guitar"
                content.body = Locale.preferredLanguages.first?.hasPrefix("vi") == true ? "Đến giờ tập đàn rồi." : "Time to practise guitar."
                content.sound = .default

                var components = DateComponents()
                components.weekday = weekday
                components.hour = hour
                components.minute = minute

                let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
                let request = UNNotificationRequest(
                    identifier: "\(idPrefix)\(weekday)",
                    content: content,
                    trigger: trigger
                )
                center.add(request)
            }
        }
    }

    static func clearExpired(plan: ProgramPlan?) {
        if plan == nil || plan?.dayIndex(on: .now) == nil {
            let ids = (1...7).map { "\(idPrefix)\($0)" }
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
        }
    }
}

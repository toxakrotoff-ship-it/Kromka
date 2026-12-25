import Foundation
import UserNotifications

enum AlertAction: String {
    case complete = "kromka.complete"
    case snooze = "kromka.snooze10"

    static let categoryID = "kromka.task.actions"
    static var category: UNNotificationCategory {
        UNNotificationCategory(
            identifier: categoryID,
            actions: [
                UNNotificationAction(
                    identifier: complete.rawValue, title: tr("Готово"), options: [.authenticationRequired]),
                UNNotificationAction(
                    identifier: snooze.rawValue, title: tr("Через 10 минут"), options: [.authenticationRequired]),
            ], intentIdentifiers: [], options: [])
    }
}

extension Shelf {
    mutating func apply(_ action: AlertAction, to request: UNNotificationRequest, now: Date = Date()) -> Bool {
        guard let id = TaskAlert.taskID(request.identifier),
            let index = tasks.firstIndex(where: { $0.id == id }),
            let current = TaskAlert(tasks[index]), current.owns(request)
        else { return false }
        switch action {
        case .complete: tasks[index].complete(now: now)
        case .snooze: tasks[index].snooze(at: now)
        }
        return true
    }
}

extension TaskAlert {
    static let previewID = "kromka.preview"
    static func taskID(_ identifier: String) -> UUID? {
        guard identifier.hasPrefix(prefix) else { return nil }
        return UUID(uuidString: String(identifier.dropFirst(prefix.count)))
    }

    static func previewRequest(now: Date = Date()) -> UNNotificationRequest {
        let demo = Todo(
            title: tr("Тест · Перерыв на кофе ☕️"),
            due: .timed(now.addingTimeInterval(300)), reminder: .before(5))
        let content = TaskAlert(demo)!.request().content
        return UNNotificationRequest(identifier: previewID, content: content, trigger: nil)
    }

    static func snoozedPreview() -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = tr("Тест · Перерыв на кофе ☕️")
        content.body = tr("Повтор через 10 минут")
        content.sound = .default
        content.categoryIdentifier = AlertAction.categoryID
        return UNNotificationRequest(
            identifier: previewID, content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 600, repeats: false))
    }

    func request() -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.categoryIdentifier = AlertAction.categoryID
        content.userInfo = ["revision": revision]
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = localDay ? .current : TimeZone(secondsFromGMT: 0)!
        var parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: fire)
        if !localDay { parts.timeZone = calendar.timeZone }
        let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
        return UNNotificationRequest(identifier: id, content: content, trigger: trigger)
    }

    func owns(_ request: UNNotificationRequest) -> Bool {
        request.identifier == id && request.content.categoryIdentifier == AlertAction.categoryID
            && request.content.userInfo["revision"] as? String == revision
    }

    func matches(_ request: UNNotificationRequest) -> Bool {
        guard let trigger = request.trigger as? UNCalendarNotificationTrigger else { return false }
        return owns(request) && request.content.title == title && request.content.body == body && !trigger.repeats
            && trigger.nextTriggerDate() == fire
    }
}

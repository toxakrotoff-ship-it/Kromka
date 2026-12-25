import Foundation

struct TaskAlert: Equatable {
    static let prefix = "kromka.todo."
    let id: String
    let title: String
    let body: String
    let fire: Date
    let localDay: Bool
    let revision: String

    init?(_ todo: Todo, calendar: Calendar = .autoupdatingCurrent) {
        guard !todo.done, let due = todo.due else { return nil }
        let rule = todo.reminder ?? .standard(for: due)
        guard let date = rule.fireDate(for: due, calendar: calendar) else { return nil }
        id = Self.prefix + todo.id.uuidString
        title = todo.title
        revision = todo.alertRevision?.uuidString ?? "initial"
        fire = todo.snoozedUntil ?? date
        localDay = !due.hasTime && todo.snoozedUntil == nil
        if todo.snoozedUntil != nil {
            var format = Date.FormatStyle.dateTime.day().month(.abbreviated).locale(Localization.shared.locale)
            format.timeZone = calendar.timeZone
            if due.hasTime { format = format.hour().minute() }
            body = tr("Повтор · Срок ") + due.date(in: calendar).formatted(format)
        } else if case .before(let minutes) = rule {
            var format = Date.FormatStyle.dateTime.day().month(.abbreviated).hour().minute().locale(
                Localization.shared.locale)
            format.timeZone = calendar.timeZone
            body =
                minutes == 0
                ? tr("Наступил срок задачи")
                : tr("Срок ") + due.date().formatted(format) + " · " + Reminder.intervalLabel(minutes).lowercased()
        } else {
            body = tr("Срок задачи сегодня")
        }
    }

    static func upcoming(_ tasks: [Todo], now: Date) -> [TaskAlert] {
        tasks.compactMap { TaskAlert($0) }.filter { $0.fire > now }.sorted { $0.fire < $1.fire }
    }
}

struct Todo: Codable, Identifiable, Equatable {
    var id = UUID()
    var title: String
    var done = false { didSet { if done != oldValue { resetAlert() } } }
    var due: Deadline? { didSet { if due != oldValue { resetAlert() } } }
    var reminder: Reminder? {
        didSet {
            guard let due else { return }
            let fallback = Reminder.standard(for: due)
            if (oldValue ?? fallback) != (reminder ?? fallback) { resetAlert() }
        }
    }
    var snoozedUntil: Date?
    var alertRevision: UUID?
    var extra: TaskDetails?
    var projectPath: String?
    var incident: String?

    private mutating func resetAlert() {
        snoozedUntil = nil
        alertRevision = UUID()
    }

    mutating func snooze(at now: Date) {
        // Calendar notifications have whole-second precision. Never fire early.
        snoozedUntil = Date(timeIntervalSince1970: ceil(now.timeIntervalSince1970 + 600))
        alertRevision = UUID()
    }
}

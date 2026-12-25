import Foundation
import CoreGraphics

struct UsageHistory {
    static let duration: TimeInterval = 60
    static let interval: TimeInterval = 2
    struct Reading {
        let time: TimeInterval
        let cpu: Double
        let ram: Double
    }
    private(set) var readings: [Reading] = []
    mutating func append(time: TimeInterval, cpu: Double, ram: Double) {
        if let last = readings.last {
            let gap = time - last.time
            if gap > 3 * Self.interval || gap < 0 { readings.removeAll() }
            else if gap < Self.interval { return }
        }
        readings.removeAll { time - $0.time > Self.duration }
        readings.append(Reading(time: time, cpu: min(100, max(0, cpu)), ram: max(0, ram)))
    }
}

struct EdgeTrigger {
    private var since: TimeInterval?
    private var screen: CGRect?
    private var away: TimeInterval?
    private var blocked = false

    static func inZone(_ point: CGPoint, screen: CGRect) -> Bool {
        screen.contains(point) && point.x < screen.minX + 4 &&
            abs(point.y - screen.midY) <= min(110, screen.height / 5)
    }

    mutating func opens(_ point: CGPoint, on frame: CGRect?, now: TimeInterval) -> Bool {
        guard let frame, Self.inZone(point, screen: frame) else {
            self = Self()
            return false
        }
        if blocked { return false }
        if screen != frame { screen = frame; since = now }
        return now - (since ?? now) >= 0.18
    }

    mutating func closes(_ point: CGPoint, panel: CGRect, busy: Bool, now: TimeInterval) -> Bool {
        if busy || panel.insetBy(dx: -18, dy: -16).contains(point) {
            away = nil
            return false
        }
        if away == nil { away = now }
        return now - (away ?? now) >= 0.48
    }

    mutating func dismissed() {
        self = Self()
        blocked = true
    }
}

enum Deadline: Codable, Equatable {
    case day(year: Int, month: Int, day: Int)
    case timed(Date)

    init(_ date: Date, timed: Bool, calendar: Calendar = .autoupdatingCurrent) {
        if timed {
            self = .timed(calendar.dateInterval(of: .minute, for: date)?.start ?? date)
        } else {
            let c = calendar.dateComponents([.year, .month, .day], from: date)
            self = .day(year: c.year!, month: c.month!, day: c.day!)
        }
    }

    var hasTime: Bool { if case .timed = self { return true }; return false }

    func date(in calendar: Calendar = .autoupdatingCurrent) -> Date {
        switch self {
        case .timed(let time): return time
        case let .day(y, m, d): return calendar.date(from: DateComponents(year: y, month: m, day: d, hour: 12)) ?? .distantPast
        }
    }

    func late(at now: Date, calendar: Calendar = .autoupdatingCurrent) -> Bool {
        if case .timed(let time) = self { return now >= time }
        return calendar.compare(now, to: date(in: calendar), toGranularity: .day) == .orderedDescending
    }

    func label(at now: Date, calendar: Calendar = .autoupdatingCurrent) -> String {
        let deadline = date(in: calendar)
        let offset = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: deadline)).day
        let day: String
        switch offset {
        case 0: day = "Сегодня"
        case 1: day = "Завтра"
        case -1: day = "Вчера"
        default:
            var fmt = Date.FormatStyle.dateTime.day().month(.abbreviated).locale(Locale(identifier: "ru_RU"))
            fmt.timeZone = calendar.timeZone
            if !calendar.isDate(now, equalTo: deadline, toGranularity: .year) { fmt = fmt.year(.twoDigits) }
            day = deadline.formatted(fmt)
        }
        guard hasTime else { return day }
        return day + String(format: "  %02d:%02d", calendar.component(.hour, from: deadline), calendar.component(.minute, from: deadline))
    }
}

enum Reminder: Codable, Equatable {
    case off
    case before(Int)
    case at(Int)

    static func standard(for deadline: Deadline) -> Reminder {
        deadline.hasTime ? .before(0) : .at(9 * 60)
    }

    func fireDate(for deadline: Deadline, calendar: Calendar = .autoupdatingCurrent) -> Date? {
        switch (self, deadline) {
        case (.off, _): return nil
        case (.before(let minutes), .timed(let time)):
            guard minutes >= 0 else { return nil }
            return time.addingTimeInterval(-Double(minutes) * 60)
        case (.at(let minute), .day):
            guard (0..<1440).contains(minute) else { return nil }
            return calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: deadline.date(in: calendar))
        default: return nil
        }
    }

    static func intervalLabel(_ minutes: Int) -> String {
        if minutes == 0 { return "В срок" }
        let h = minutes / 60, m = minutes % 60
        if h == 0 { return "За \(m) мин" }
        if m == 0 { return "За \(h) ч" }
        return "За \(h) ч \(m) мин"
    }
}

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
            var format = Date.FormatStyle.dateTime.day().month(.abbreviated).locale(Locale(identifier: "ru_RU"))
            format.timeZone = calendar.timeZone
            if due.hasTime { format = format.hour().minute() }
            body = "Повтор · Срок " + due.date(in: calendar).formatted(format)
        } else if case .before(let minutes) = rule {
            var format = Date.FormatStyle.dateTime.day().month(.abbreviated).hour().minute().locale(Locale(identifier: "ru_RU"))
            format.timeZone = calendar.timeZone
            body = minutes == 0 ? "Наступил срок задачи" : "Срок " + due.date().formatted(format) + " · " + Reminder.intervalLabel(minutes).lowercased()
        } else { body = "Срок задачи сегодня" }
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

struct Shelf: Codable, Equatable {
    var apps: [String]
    var folders: [String]
    var tasks: [Todo] = []

    static func initial() -> Self {
        let apps = ["/Applications/Safari.app", "/System/Applications/Mail.app",
                    "/System/Applications/Notes.app", "/System/Applications/Calendar.app",
                    "/System/Applications/Utilities/Terminal.app", "/System/Applications/System Settings.app"]
        return Shelf(apps: apps.filter { FileManager.default.fileExists(atPath: $0) }, folders: [])
    }

    mutating func addTask(_ value: String, due: Deadline? = nil, reminder: Reminder? = nil) {
        let clean = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if !clean.isEmpty { tasks.insert(Todo(title: clean, due: due, reminder: due == nil ? nil : reminder), at: 0) }
    }

    static func label(_ path: String) -> String {
        URL(fileURLWithPath: path).lastPathComponent
    }
}

struct PanelLayout {
    static let width: CGFloat = 362

    static func height(screen: CGFloat, events: Int, tasks: Int) -> CGFloat {
        let rows = CGFloat(min(events, 3)) * 25 + CGFloat(min(tasks, 2)) * 36
        return min(screen - 20, 576 + rows)
    }

    static func fitted(screen: CGFloat, current: CGFloat, content: CGFloat, viewport: CGFloat) -> CGFloat {
        let chrome = current - viewport
        return min(screen - 20, max(106, ceil(chrome + content + 10)))
    }

    static func thumb(content: CGFloat, viewport: CGFloat, offset: CGFloat) -> CGRect? {
        let overflow = content - viewport
        guard viewport > 0, overflow > 1 else { return nil }
        let length = min(viewport, max(22, min(80, viewport * viewport / content)))
        let position = min(1, max(0, offset / overflow))
        return CGRect(x: 0, y: (viewport - length) * position, width: 2.5, height: length)
    }
}

struct AgendaRow: Equatable {
    let time: String
    let title: String
}

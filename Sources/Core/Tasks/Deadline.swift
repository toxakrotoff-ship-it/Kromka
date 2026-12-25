import Foundation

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

    var hasTime: Bool {
        if case .timed = self { return true }
        return false
    }

    func date(in calendar: Calendar = .autoupdatingCurrent) -> Date {
        switch self {
        case .timed(let time): return time
        case .day(let y, let m, let d):
            return calendar.date(from: DateComponents(year: y, month: m, day: d, hour: 12)) ?? .distantPast
        }
    }

    func late(at now: Date, calendar: Calendar = .autoupdatingCurrent) -> Bool {
        if case .timed(let time) = self { return now >= time }
        return calendar.compare(now, to: date(in: calendar), toGranularity: .day) == .orderedDescending
    }

    func label(at now: Date, calendar: Calendar = .autoupdatingCurrent) -> String {
        let deadline = date(in: calendar)
        let offset = calendar.dateComponents(
            [.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: deadline)
        ).day
        let day: String
        switch offset {
        case 0: day = tr("Сегодня")
        case 1: day = tr("Завтра")
        case -1: day = tr("Вчера")
        default:
            var fmt = Date.FormatStyle.dateTime.day().month(.abbreviated).locale(Localization.shared.locale)
            fmt.timeZone = calendar.timeZone
            if !calendar.isDate(now, equalTo: deadline, toGranularity: .year) { fmt = fmt.year(.twoDigits) }
            day = deadline.formatted(fmt)
        }
        guard hasTime else { return day }
        return day
            + String(
                format: "  %02d:%02d", calendar.component(.hour, from: deadline),
                calendar.component(.minute, from: deadline))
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
            return calendar.date(
                bySettingHour: minute / 60, minute: minute % 60, second: 0, of: deadline.date(in: calendar))
        default: return nil
        }
    }

    static func intervalLabel(_ minutes: Int) -> String {
        if minutes == 0 { return tr("В срок") }
        let h = minutes / 60
        let m = minutes % 60
        if h == 0 { return tr("За %@ мин", String(m)) }
        if m == 0 { return tr("За %@ ч", String(h)) }
        return tr("За %@ ч %@ мин", String(h), String(m))
    }
}

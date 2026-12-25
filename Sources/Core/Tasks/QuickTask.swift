import Foundation

enum QuickTask {
    static func parse(
        _ input: String, due manual: Deadline? = nil, reminder: Reminder? = nil,
        now: Date = Date(), calendar: Calendar = .autoupdatingCurrent
    ) -> Todo? {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        let raw = text
        func take(_ pattern: String) -> [String]? {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
                let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text))
            else { return nil }
            let captures = (0..<match.numberOfRanges).map { i in
                Range(match.range(at: i), in: text).map { String(text[$0]) } ?? ""
            }
            text.replaceSubrange(Range(match.range, in: text)!, with: " ")
            return captures
        }
        func number(_ value: String) -> Int { Int(value) ?? 0 }
        func duration(_ match: [String]) -> Int {
            let hours = ["ч", "h"].contains(String(match[2].lowercased().prefix(1)))
            return number(match[1]) * (hours ? 60 : 1)
        }
        let ruInterval = #"(\d{1,3})\s*(мин\p{L}*|м|час\p{L}*|ч)"#
        let enInterval = #"(\d{1,3})\s*(minutes?|mins?|m|hours?|hrs?|h)"#
        var info = TaskDetails()
        if let tag = take(#"(?<!\S)#([\p{L}\p{N}_-]+)"#) { info.tag = tag[1] }
        if take(#"(?<!\S)!{1,3}(?!\S)|\b(?:срочно|urgent)\b"#) != nil { info.importance = .high }
        if take(#"\b(каждый день|ежедневно|every day|daily)\b"#) != nil {
            info.cycle = .daily
        } else if take(#"\b(?:по будням|(?:on )?weekdays|every weekday)\b"#) != nil {
            info.cycle = .business
        } else if take(#"\b(каждую неделю|еженедельно|every week|weekly)\b"#) != nil {
            info.cycle = .weekly
        } else if take(#"\b(каждый месяц|ежемесячно|every month|monthly)\b"#) != nil {
            info.cycle = .monthly
        }
        var due = manual
        var alert = reminder
        if due == nil {
            if let rel = take(#"\bчерез\s+\#(ruInterval)\b"#) ?? take(#"\bin\s+\#(enInterval)\b"#) {
                let minutes = duration(rel)
                due = Deadline(now.addingTimeInterval(Double(minutes * 60)), timed: true, calendar: calendar)
            } else {
                var date: Date?
                if let day = take(#"\b(сегодня|завтра|послезавтра|today|tomorrow|(?:the )?day after tomorrow)\b"#) {
                    let offset: Int
                    switch day[1].lowercased() {
                    case "сегодня", "today": offset = 0
                    case "завтра", "tomorrow": offset = 1
                    default: offset = 2
                    }
                    date = calendar.date(byAdding: .day, value: offset, to: now)
                } else if let day = take(#"(?<!\S)(\d{1,2})\.(\d{1,2})(?:\.(\d{4}))?(?!\S)"#) {
                    let y = Int(day[3]) ?? calendar.component(.year, from: now)
                    let d = number(day[1])
                    let m = number(day[2])
                    guard let value = calendar.date(from: DateComponents(year: y, month: m, day: d)),
                        calendar.component(.day, from: value) == d, calendar.component(.month, from: value) == m
                    else { return Todo(title: raw) }
                    date =
                        day[3].isEmpty && calendar.compare(value, to: now, toGranularity: .day) == .orderedAscending
                        ? calendar.date(byAdding: .year, value: 1, to: value) : value
                }
                if let t = take(#"(?<!\S)(?:(?:в|at)\s+)?([01]?\d|2[0-3]):([0-5]\d)(?!\S)"#),
                    var when = calendar.date(
                        bySettingHour: number(t[1]), minute: number(t[2]), second: 0, of: date ?? now)
                {
                    if date == nil && when <= now { when = calendar.date(byAdding: .day, value: 1, to: when) ?? when }
                    due = .timed(when)
                } else if let date {
                    due = Deadline(date, timed: false, calendar: calendar)
                } else if info.cycle != .never {
                    due = Deadline(now, timed: false, calendar: calendar)
                }
            }
            if due?.hasTime == true,
                let lead = take(#"\bза\s+\#(ruInterval)\b"#) ?? take(#"\b\#(enInterval)\s+before\b"#)
            {
                let minutes = duration(lead)
                guard minutes <= 2939 else { return Todo(title: raw) }
                alert = .before(minutes)
            }
        }
        if info.cycle == .business, let first = due,
            [1, 7].contains(calendar.component(.weekday, from: first.date(in: calendar)))
        {
            due = Cycle.business.next(first, after: first.date(in: calendar), calendar: calendar) ?? first
        }
        let title = text.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        guard !title.isEmpty else { return Todo(title: raw, due: manual, reminder: reminder) }
        var task = Todo(title: title, due: due, reminder: alert)
        if info != TaskDetails() { task.details = info }
        return task
    }
}

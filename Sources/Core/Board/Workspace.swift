import Foundation

enum WidgetSize: String, CaseIterable, Codable {
    case small = "S", medium = "M", large = "L"
    func pick<T>(_ s: T, _ m: T, _ l: T) -> T { self == .small ? s : self == .medium ? m : l }
}

struct Board: Codable, Equatable {
    static let key = "board.v2"
    var order: [SectionID] = [.apps, .folders, .player, .limits, .calendar, .tasks, .metrics, .clipboard, .git, .web, .ssh, .devices]
    var second: Set<SectionID> = [.clipboard, .git, .web, .ssh, .devices]
    var sizes: [SectionID: WidgetSize] = [:]
    var folded: Set<SectionID> = []
    var auto = false
    var day: Theme = .frost
    var night: Theme = .midnight
    var dynamic = false
    var edge = true
    var mini = false
    func size(_ key: SectionID) -> WidgetSize { sizes[key] ?? .medium }
    func page(_ index: Int) -> [SectionID] { order.filter { second.contains($0) == (index == 1) } }
    mutating func move(_ key: SectionID, to target: SectionID) {
        guard key != target, let index = order.firstIndex(of: target), let start = order.firstIndex(of: key) else { return }
        order.remove(at: start)
        order.insert(key, at: index)
        if second.contains(target) { second.insert(key) } else { second.remove(key) }
    }
    mutating func swapPage(_ key: SectionID) {
        if !second.insert(key).inserted { second.remove(key) }
    }
    mutating func fold(_ key: SectionID) {
        if !folded.insert(key).inserted { folded.remove(key) }
    }
    func theme(_ manual: Theme, hour: Int) -> Theme {
        auto ? ((7..<20).contains(hour) ? day : night) : manual
    }
    static func load(_ defaults: UserDefaults) -> Board {
        guard let data = defaults.data(forKey: key), var board = try? JSONDecoder().decode(Self.self, from: data) else { return Board() }
        var seen = Set<SectionID>()
        board.order = (board.order + Board().order).filter { seen.insert($0).inserted }
        return board
    }
}

enum Importance: String, CaseIterable, Codable {
    case low = "Низкий", normal = "Обычный", high = "Высокий"
}
enum Cycle: String, CaseIterable, Codable {
    case never = "Нет", daily = "Каждый день", business = "По будням", weekly = "Каждую неделю", monthly = "Каждый месяц"

    func next(_ due: Deadline, after now: Date, calendar: Calendar = .autoupdatingCurrent) -> Deadline? {
        guard self != .never else { return nil }
        let start = due.date(in: calendar)
        let unit: Calendar.Component = self == .monthly ? .month : .day
        let step = self == .weekly ? 7 : 1
        let delta = calendar.dateComponents([unit], from: start, to: now).value(for: unit) ?? 0
        var offset = max(1, delta / step) * step
        for _ in 0..<8 {
            guard let future = calendar.date(byAdding: unit, value: offset, to: start) else { return nil }
            let next = Deadline(future, timed: due.hasTime, calendar: calendar)
            if !next.late(at: now, calendar: calendar) && (self != .business || ![1,7].contains(calendar.component(.weekday, from: future))) { return next }
            offset += step
        }
        return nil
    }
}

struct Subtask: Identifiable, Codable, Equatable {
    var id = UUID()
    var title: String
    var done = false
}
struct TaskDetails: Codable, Equatable {
    var tag = ""
    var importance = Importance.normal
    var cycle = Cycle.never
    var steps: [Subtask] = []
}
extension Todo {
    var details: TaskDetails {
        get { extra ?? TaskDetails() }
        set { extra = newValue }
    }
    mutating func complete(now: Date = Date(), calendar: Calendar = .autoupdatingCurrent) {
        if let due, let next = details.cycle.next(due, after: now, calendar: calendar) {
            self.due = next
            for i in details.steps.indices { details.steps[i].done = false }
        } else { done = true }
    }
}

extension Shelf {
    mutating func moveTask(_ id: UUID, to target: UUID) {
        guard let a = tasks.firstIndex(where: { $0.id == id }), let b = tasks.firstIndex(where: { $0.id == target }), a != b else { return }
        let value = tasks.remove(at: a)
        tasks.insert(value, at: b)
    }
}
enum QuickTask {
    static func parse(_ input: String, due manual: Deadline? = nil, reminder: Reminder? = nil,
                      now: Date = Date(), calendar: Calendar = .autoupdatingCurrent) -> Todo? {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        let raw = text
        func take(_ pattern: String) -> [String]? {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
                  let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
            let captures = (0..<match.numberOfRanges).map { i in Range(match.range(at: i), in: text).map { String(text[$0]) } ?? "" }
            text.replaceSubrange(Range(match.range, in: text)!, with: " ")
            return captures
        }
        func number(_ value: String) -> Int { Int(value) ?? 0 }
        var info = TaskDetails()
        if let tag = take(#"(?<!\S)#([\p{L}\p{N}_-]+)"#) { info.tag = tag[1] }
        if take(#"(?<!\S)!{1,3}(?!\S)|\bсрочно\b"#) != nil { info.importance = .high }
        if take(#"\b(каждый день|ежедневно)\b"#) != nil { info.cycle = .daily }
        else if take(#"\bпо будням\b"#) != nil { info.cycle = .business }
        else if take(#"\b(каждую неделю|еженедельно)\b"#) != nil { info.cycle = .weekly }
        else if take(#"\b(каждый месяц|ежемесячно)\b"#) != nil { info.cycle = .monthly }
        var due = manual
        var alert = reminder
        if due == nil {
            if let rel = take(#"\bчерез\s+(\d{1,3})\s*(мин\p{L}*|м|час\p{L}*|ч)\b"#) {
                let minutes = number(rel[1]) * (rel[2].lowercased().hasPrefix("ч") ? 60 : 1)
                due = Deadline(now.addingTimeInterval(Double(minutes * 60)), timed: true, calendar: calendar)
            } else {
                var date: Date?
                if let day = take(#"\b(сегодня|завтра|послезавтра)\b"#) {
                    let offset = ["сегодня":0,"завтра":1,"послезавтра":2][day[1].lowercased()]!
                    date = calendar.date(byAdding: .day, value: offset, to: now)
                } else if let day = take(#"(?<!\S)(\d{1,2})\.(\d{1,2})(?:\.(\d{4}))?(?!\S)"#) {
                    let y = Int(day[3]) ?? calendar.component(.year, from: now)
                    let d = number(day[1]), m = number(day[2])
                    guard let value = calendar.date(from: DateComponents(year: y, month: m, day: d)),
                          calendar.component(.day, from: value) == d, calendar.component(.month, from: value) == m else { return Todo(title: raw) }
                    date = day[3].isEmpty && calendar.compare(value, to: now, toGranularity: .day) == .orderedAscending
                        ? calendar.date(byAdding: .year, value: 1, to: value) : value
                }
                if let t = take(#"(?<!\S)(?:в\s+)?([01]?\d|2[0-3]):([0-5]\d)(?!\S)"#),
                   var when = calendar.date(bySettingHour: number(t[1]), minute: number(t[2]), second: 0, of: date ?? now) {
                    if date == nil && when <= now { when = calendar.date(byAdding: .day, value: 1, to: when) ?? when }
                    due = .timed(when)
                } else if let date { due = Deadline(date, timed: false, calendar: calendar) }
                else if info.cycle != .never { due = Deadline(now, timed: false, calendar: calendar) }
            }
            if due?.hasTime == true, let lead = take(#"\bза\s+(\d{1,3})\s*(мин\p{L}*|м|час\p{L}*|ч)\b"#) {
                let minutes = number(lead[1]) * (lead[2].lowercased().hasPrefix("ч") ? 60 : 1)
                guard minutes <= 2939 else { return Todo(title: raw) }
                alert = .before(minutes)
            }
        }
        if info.cycle == .business, let first = due,
           [1,7].contains(calendar.component(.weekday,from:first.date(in:calendar))) {
            due = Cycle.business.next(first,after:first.date(in:calendar),calendar:calendar) ?? first
        }
        let title = text.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        guard !title.isEmpty else { return Todo(title: raw, due: manual, reminder: reminder) }
        var task = Todo(title: title, due: due, reminder: alert)
        if info != TaskDetails() { task.details = info }
        return task
    }
}

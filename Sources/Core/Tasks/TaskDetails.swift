import Foundation

enum Importance: String, CaseIterable, Codable {
    case low = "Низкий"
    case normal = "Обычный"
    case high = "Высокий"
}
enum Cycle: String, CaseIterable, Codable {
    case never = "Нет"
    case daily = "Каждый день"
    case business = "По будням"
    case weekly = "Каждую неделю"
    case monthly = "Каждый месяц"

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
            if !next.late(at: now, calendar: calendar)
                && (self != .business || ![1, 7].contains(calendar.component(.weekday, from: future)))
            {
                return next
            }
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
        } else {
            done = true
        }
    }
}

extension Shelf {
    mutating func moveTask(_ id: UUID, to target: UUID) {
        guard let a = tasks.firstIndex(where: { $0.id == id }), let b = tasks.firstIndex(where: { $0.id == target }),
            a != b
        else { return }
        let value = tasks.remove(at: a)
        tasks.insert(value, at: b)
    }
}

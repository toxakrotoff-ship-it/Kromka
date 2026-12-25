import Foundation

enum NowAction: Hashable {
    case meeting(URL?)
    case outage(String)
    case task(UUID)
    case quota
    case project(String)
    case summary, build, command
}
struct NowItem: Equatable {
    let action: NowAction
    let title: String
    let detail: String
    let symbol: String
    var priority: Int {
        switch action {
        case .meeting: return 0
        case .outage: return 1
        case .command: return 2
        case .build: return 3
        case .task: return 4
        case .quota: return 5
        case .summary: return 6
        case .project: return 7
        }
    }
    static func pick(_ items: [NowItem]) -> NowItem? { items.min { $0.priority < $1.priority } }
    static func nextTask(_ tasks: [Todo], now: Date) -> Todo? {
        let end = Calendar.current.dateInterval(of: .day, for: now)?.end ?? now
        return tasks.filter { !$0.done && ($0.details.importance == .high || ($0.due?.date() ?? .distantFuture) < end) }
            .min { ($0.due?.date() ?? .distantFuture) < ($1.due?.date() ?? .distantFuture) }
    }
}
extension AgendaRow {
    func imminent(_ now: Date) -> Bool {
        guard let start, let end else { return false }
        return start.timeIntervalSince(now) <= 300 && now < end && now.timeIntervalSince(start) < 900
    }
    static func meetingURL(_ input: String) -> URL? {
        guard let u = URL(string: input), u.scheme?.lowercased() == "https", let host = u.host?.lowercased(),
            u.user == nil, u.password == nil,
            [
                "meet.google.com", "zoom.us", "teams.microsoft.com", "teams.live.com", "webex.com",
                "telemost.yandex.ru", "calls.vk.com", "meet.jit.si", "kontur.ru", "meet.mts.ru",
            ].contains(where: { host == $0 || host.hasSuffix("." + $0) })
        else { return nil }
        return u
    }
}

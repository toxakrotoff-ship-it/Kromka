import Foundation

enum LayoutPreset: String, CaseIterable, Codable {
    case custom = "Моя панель"
    case minimal = "Минимум"
    case personal = "Личное"
    case work = "Работа"
    case evening = "Вечер"
    var visible: Set<SectionID> {
        switch self {
        case .minimal: return [.tasks, .calendar, .apps]
        case .personal: return [.apps, .folders, .calendar, .tasks, .player, .clipboard, .devices]
        case .work: return [.apps, .folders, .calendar, .tasks, .limits, .metrics, .git, .web, .ssh, .clipboard]
        case .evening: return [.apps, .player, .devices, .metrics]
        case .custom: return Set(SectionID.allCases)
        }
    }
}
struct LayoutSnapshot: Codable, Equatable {
    var board: Board
    var hidden: Set<SectionID>
    var now: Bool
}
struct Modes: Codable, Equatable {
    static let key = "modes.v1"
    var profile = LayoutPreset.custom
    var layouts = [LayoutPreset: LayoutSnapshot]()
    var right = false
    var screen: String?
    var hotkey = false
    var shortcut = ""
    var runOnResume = false
    var focus: FocusSession?
    mutating func switchTo(_ next: LayoutPreset, current: LayoutSnapshot) -> LayoutSnapshot {
        layouts[profile] = current
        profile = next
        if let saved = layouts[next] { return saved }
        var board = Board()
        board.sizes = Dictionary(uniqueKeysWithValues: SectionID.allCases.map { ($0, WidgetSize.small) })
        board.order = [
            .tasks, .calendar, .apps, .folders, .player, .limits, .metrics, .clipboard, .git, .web, .ssh, .devices,
        ]
        if next == .work { board.second.insert(.limits) }
        return LayoutSnapshot(board: board, hidden: Set(SectionID.allCases).subtracting(next.visible), now: true)
    }
}
struct FocusSession: Codable, Equatable {
    var task: UUID?
    let end: Date
}

struct HealthEvent: Identifiable, Codable, Equatable {
    var id = UUID()
    let key: String
    let time: Date
    let down: Bool
    var since: Date?
}
struct HealthLog: Codable, Equatable {
    private(set) var events = [HealthEvent]()
    private(set) var active = [String: Date]()
    mutating func record(_ notice: ResourceNotice, at time: Date) {
        for id in notice.ids {
            guard notice.down != (active[id] != nil) else { continue }
            events.insert(HealthEvent(key: id, time: time, down: notice.down, since: active[id]), at: 0)
            active[id] = notice.down ? time : nil
        }
        events = Array(events.prefix(80))
    }
    mutating func retain(_ ids: Set<String>) {
        events.removeAll { !ids.contains($0.key) }
        active = active.filter { ids.contains($0.key) }
    }
}

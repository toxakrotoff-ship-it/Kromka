import Foundation

enum WidgetSize: String, CaseIterable, Codable {
    case small = "S"
    case medium = "M"
    case large = "L"

    func pick<T>(_ small: T, _ medium: T, _ large: T) -> T {
        switch self {
        case .small: return small
        case .medium: return medium
        case .large: return large
        }
    }
}

struct Board: Codable, Equatable {
    static let key = "board.v2"
    var order: [SectionID] = [
        .apps, .folders, .player, .limits, .calendar, .tasks, .metrics, .clipboard, .git, .web, .ssh, .devices,
    ]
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
        guard key != target, let index = order.firstIndex(of: target), let start = order.firstIndex(of: key) else {
            return
        }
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
        guard auto else { return manual }
        return (7..<20).contains(hour) ? day : night
    }
    static func load(_ defaults: UserDefaults) -> Board {
        guard var board = defaults.readJSON(Self.self, forKey: key) else { return Board() }
        var seen = Set<SectionID>()
        board.order = (board.order + Board().order).filter { seen.insert($0).inserted }
        return board
    }
}

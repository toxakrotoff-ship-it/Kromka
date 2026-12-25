import Foundation

struct Shelf: Codable, Equatable {
    var apps: [String]
    var folders: [String]
    var tasks: [Todo] = []

    static func initial() -> Self {
        let apps = [
            "/Applications/Safari.app", "/System/Applications/Mail.app",
            "/System/Applications/Notes.app", "/System/Applications/Calendar.app",
            "/System/Applications/Utilities/Terminal.app", "/System/Applications/System Settings.app",
        ]
        return Shelf(apps: apps.filter { FileManager.default.fileExists(atPath: $0) }, folders: [])
    }

    @discardableResult
    mutating func addTask(_ value: String, due: Deadline? = nil, reminder: Reminder? = nil, project: String? = nil)
        -> Bool
    {
        guard var item = QuickTask.parse(value, due: due, reminder: reminder) else { return false }
        item.projectPath = project
        tasks.insert(item, at: 0)
        return true
    }

    static func label(_ path: String) -> String {
        URL(fileURLWithPath: path).lastPathComponent
    }
}

struct AgendaRow: Equatable {
    let time: String
    let title: String
    var start: Date?
    var end: Date?
    var join: URL?
}

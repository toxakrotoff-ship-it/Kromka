import Foundation

struct Project: Codable, Equatable {
    var note = ""
    var finder = true
    var editor = false
    var terminal = false
    var openLinks = false
    var links: [URL] = []
    var ssh: String?
    static func link(_ input: String) -> URL? {
        guard let url = URL(string: input.trimmingCharacters(in: .whitespacesAndNewlines)),
            url.scheme?.lowercased() == "https",
            let host = url.host, !host.isEmpty, url.user == nil, url.password == nil
        else { return nil }
        return url
    }
}

struct Workspace: Codable, Equatable {
    static let key = "workspace.v1"
    var selected: String?
    var recent = [String]()
    var projects = [String: Project]()
    mutating func select(_ path: String?) {
        selected = path
        guard let path else { return }
        recent.removeAll { $0 == path }
        recent.insert(path, at: 0)
        recent = Array(recent.prefix(10))
    }
    func matches(_ task: Todo, folders: [String]) -> Bool {
        guard let selected else { return true }
        if let path = task.projectPath { return selected == path }
        let name = Shelf.label(selected)
        return !task.details.tag.isEmpty && task.details.tag.caseInsensitiveCompare(name) == .orderedSame
            && folders.filter { Shelf.label($0).caseInsensitiveCompare(name) == .orderedSame }.count == 1
    }
}
extension Shelf {
    mutating func recordIssue(_ host: String, project: String?) {
        guard !tasks.contains(where: { $0.incident == host && !$0.done }) else { return }
        tasks.insert(
            Todo(title: tr("Проверить сайт: %@", SiteProbe.label(host)), projectPath: project, incident: host), at: 0)
    }
}

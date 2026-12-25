import SwiftUI

extension Model {
    func projectName(_ path: String) -> String {
        let name = Shelf.label(path)
        return shelf.folders.filter { Shelf.label($0) == name }.count > 1 ? path : name
    }
    func inContext(_ task: Todo) -> Bool {
        task.id == highlightedTask || workspace.matches(task, folders: shelf.folders)
    }
    var currentTasks: [Todo] { shelf.tasks.filter(inContext) }
    func choose(_ path: String?) {
        highlightedTask = nil
        workspace.select(path)
        drawer = nil
        switchPage(0)
        if path != nil && shows(.git) { tools.reload(.git, paths: shelf.folders) }
    }
    func issue(_ key: String) {
        let paths = shelf.folders.filter { tools.endpoints.links[$0] == key }
        let project = paths.count == 1 ? paths.first : nil
        shelf.recordIssue(key, project: project)
        if let task = shelf.tasks.first(where: { $0.incident == key && !$0.done }) { revealTask(task.id) }
    }
    func contextItems() -> [NowItem] {
        var result = [NowItem]()
        if let commandResult {
            result.append(
                .init(action: .command, title: commandResult, detail: tr("Быстрая команда Apple"), symbol: "command"))
        }
        if artifactChanged, let artifact {
            result.append(
                .init(
                    action: .build, title: artifact.lastPathComponent, detail: tr("Результат сборки изменился"),
                    symbol: "hammer"))
        }
        let news = tools.history.events.filter { $0.time > since }
        if !news.isEmpty {
            result.append(
                .init(
                    action: .summary, title: tr("За время отсутствия"),
                    detail: tr("Изменений доступности: %@", String(news.count)), symbol: "clock.arrow.circlepath"))
        }
        if let path = workspace.selected {
            let p = workspace.projects[path] ?? Project()
            if !p.note.isEmpty {
                result.append(
                    .init(
                        action: .project(path), title: p.note, detail: tr("Продолжить"), symbol: "arrow.forward.circle")
                )
            }
        }
        return result
    }
    func performContext(_ action: NowAction) {
        if case .project(let path) = action { resume(path) }
        if action == .command {
            commandResult = nil
            if let artifact { NSWorkspace.shared.activateFileViewerSelecting([artifact]) }
        }
        if action == .summary { drawer = .activity }
        if action == .build, let artifact {
            NSWorkspace.shared.activateFileViewerSelecting([artifact])
            artifactChanged = false
            artifactDate = nil
        }
    }
    func resume(_ path: String) {
        guard shelf.folders.contains(path), FileManager.default.fileExists(atPath: path) else {
            message = tr("Не найдено — ") + Shelf.label(path)
            return
        }
        let project = workspace.projects[path] ?? Project()
        let url = URL(fileURLWithPath: path, isDirectory: true)
        let space = NSWorkspace.shared
        let apps = [
            project.editor ? "/Applications/Cursor.app" : nil,
            project.terminal ? "/System/Applications/Utilities/Terminal.app" : nil,
        ].compactMap { $0 }
        if let absent = apps.first(where: { !FileManager.default.fileExists(atPath: $0) }) {
            message = tr("Не найдено — ") + Shelf.label(absent)
            return
        }
        var links = project.openLinks ? project.links.filter { Project.link($0.absoluteString) != nil } : []
        if project.openLinks, let host = tools.endpoints.links[path], let url = SiteProbe.address(host),
            !links.contains(url)
        {
            links.append(url)
        }
        workspace.select(path)
        Task {
            do {
                if project.finder || (apps.isEmpty && links.isEmpty) {
                    guard space.open(url) else { throw CocoaError(.fileReadUnknown) }
                }
                for link in links { guard space.open(link) else { throw CocoaError(.fileReadUnknown) } }
                for app in apps {
                    _ = try await space.open(
                        [url], withApplicationAt: URL(fileURLWithPath: app), configuration: .init())
                }
                if modes.runOnResume { runShortcut() }
                hide()
            } catch { message = error.localizedDescription }
        }
    }
}
struct ProjectBar: View {
    @ObservedObject var m: Model
    @ObservedObject var tools: ToolStore
    let showResume: Bool
    var body: some View {
        if let path = m.workspace.selected {
            HStack(spacing: 8) {
                Button {
                    m.drawer = .projects
                } label: {
                    Label(m.projectName(path), systemImage: "folder.fill").fontWeight(.semibold).lineLimit(1)
                        .truncationMode(.middle)
                    Image(systemName: "chevron.down").font(.caption)
                }
                Spacer(minLength: 0)
                if let host = tools.endpoints.links[path], m.shows(.web), let site = tools.sites[host] {
                    Button {
                        m.revealSection(.web)
                    } label: {
                        Text(site.status == 0 ? "HTTP !" : "HTTP " + String(site.status)).foregroundStyle(
                            site.up ? m.appearance.panel.accent.color : Color.orange)
                    }.font(.caption).help(host)
                }
                if m.shows(.git), let repo = tools.repos[path] {
                    Text(repo.branch + " · " + String(repo.changes) + " Δ" + (repo.ahead > 0 ? " ↑\(repo.ahead)" : ""))
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle).help(
                            repo.changesLabel)
                }
                if showResume {
                    Button {
                        m.resume(path)
                    } label: {
                        Image(systemName: "play.fill").frame(width: 23, height: 24)
                    }.foregroundStyle(m.appearance.panel.accent.color).help(tr("Продолжить"))
                }
                Button {
                    m.choose(nil)
                } label: {
                    Image(systemName: "xmark.circle")
                }.help(tr("Все проекты"))
            }.padding(.horizontal, 6)
        }
    }
}

struct ProjectsView: View {
    @ObservedObject var m: Model
    @ObservedObject var tools: ToolStore
    @State private var url = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Button(tr("Все проекты")) { m.choose(nil) }
                Spacer()
                Button(tr("Добавить проект")) {
                    let old = m.shelf.folders
                    m.select(app: false)
                    if let path = m.shelf.folders.last, old != m.shelf.folders { m.workspace.select(path) }
                }
            }.foregroundStyle(m.appearance.panel.accent.color)
            if let path = m.workspace.selected { settings(path).id(path) }
            Divider()
            Text(tr("Сначала недавние")).font(.caption).foregroundStyle(.secondary)
            let paths =
                m.workspace.recent.filter(m.shelf.folders.contains)
                + m.shelf.folders.filter { !m.workspace.recent.contains($0) }
            ForEach(paths, id: \.self) { path in
                HStack {
                    Button {
                        m.choose(path)
                    } label: {
                        Label(
                            m.projectName(path),
                            systemImage: path == m.workspace.selected ? "checkmark.circle.fill" : "folder"
                        ).lineLimit(1).truncationMode(.middle)
                    }.help(path)
                    Spacer()
                    Button {
                        m.workspace.select(path)
                        url = ""
                    } label: {
                        Image(systemName: "slider.horizontal.3").frame(width: 26, height: 24)
                    }.help(tr("Настроить"))
                }
            }
        }
    }
    func settings(_ path: String) -> some View {
        let project = Binding<Project>(
            get: { m.workspace.projects[path] ?? Project() }, set: { m.workspace.projects[path] = $0 })
        return VStack(alignment: .leading, spacing: 9) {
            Text(m.projectName(path)).font(.headline).lineLimit(1).truncationMode(.middle)
            TextField(tr("С чего продолжить?"), text: project.note, axis: .vertical).lineLimit(1...3)
            Text(tr("Открывать вместе")).font(.caption).foregroundStyle(.secondary)
            HStack {
                Toggle("Finder", isOn: project.finder)
                Toggle("Cursor", isOn: project.editor)
                Toggle("Terminal", isOn: project.terminal)
            }
            Toggle(tr("Сайт и ссылки"), isOn: project.openLinks)
            if !tools.endpoints.hosts.isEmpty {
                Picker(
                    tr("Сайт"),
                    selection: Binding(
                        get: { tools.endpoints.links[path] ?? "" },
                        set: { tools.endpoints.links[path] = $0.isEmpty ? nil : $0 })
                ) {
                    Text(tr("Без сайта")).tag("")
                    ForEach(tools.endpoints.hosts, id: \.self) { Text($0).tag($0) }
                }
            }
            if !tools.endpoints.favorites.isEmpty {
                Picker("SSH", selection: project.ssh) {
                    Text(tr("По имени папки")).tag(nil as String?)
                    ForEach(tools.endpoints.favorites, id: \.self) { Text($0).tag(Optional($0)) }
                }
            }
            ForEach(project.wrappedValue.links, id: \.self) { link in
                HStack {
                    Link(link.absoluteString, destination: link).lineLimit(1)
                    Spacer()
                    Button {
                        project.wrappedValue.links.removeAll { $0 == link }
                    } label: {
                        Image(systemName: "minus.circle")
                    }
                }
            }
            HStack {
                TextField("https://", text: $url)
                Button(tr("Добавить")) {
                    if let link = Project.link(url), !project.wrappedValue.links.contains(link) {
                        project.wrappedValue.links.append(link)
                    }
                    url = ""
                }.disabled(Project.link(url) == nil)
            }
            Button(tr("Продолжить")) { m.resume(path) }.buttonStyle(.borderedProminent)
        }.tint(m.appearance.panel.accent.color).toggleStyle(.checkbox).textFieldStyle(.roundedBorder).controlSize(
            .small
        ).panelCard()
    }
}

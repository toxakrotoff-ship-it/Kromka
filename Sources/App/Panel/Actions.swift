import SwiftUI

enum Drawer: String {
    case search = "Поиск"
    case projects = "Проекты"
    case tray = "Карман"
    case modes = "Режимы и действия"
    case activity = "История доступности"
    case audio = "Аудиоустройства"
}

struct ActionMenu: View {
    @ObservedObject var m: Model
    @ViewBuilder var forFocus: some View {
        ForEach([15, 25, 50], id: \.self) { minutes in
            Button(tr("%@ мин", String(minutes))) {
                m.startFocus(m.currentTasks.first(where: { !$0.done })?.id, minutes: minutes)
            }
        }
    }
    var body: some View {
        Menu {
            Button(tr("Поиск")) { m.drawer = .search }.keyboardShortcut("f")
            Button(tr("Карман"), systemImage: "tray") { m.drawer = .tray }
            Button(tr("Проекты")) { m.drawer = .projects }
            Menu(tr("Фокус")) {
                forFocus
            }
            Button(tr("История доступности")) { m.drawer = .activity }
            Button(tr("Аудиоустройства")) { m.drawer = .audio }
            Divider()
            Toggle(tr("Приватный режим"), isOn: $m.privacy)
            Button(tr("Режимы и действия")) { m.drawer = .modes }
            Button(tr("Оформление…")) { m.customize(.panel) }
        } label: {
            Image(systemName: "ellipsis.circle").font(.system(size: 15)).frame(width: 23, height: 30)
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help(tr("Действия"))
    }
}
struct DrawerView: View {
    @ObservedObject var m: Model
    let drawer: Drawer
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if drawer != .tray {
                Text(tr(drawer.rawValue)).font(.headline).frame(maxWidth: .infinity, alignment: .leading)
            }
            switch drawer {
            case .modes: ModesView(m: m)
            case .audio: AudioView(m: m)
            case .activity: ActivityView(tools: m.tools, since: m.since)
            case .tray: TrayView(m: m)
            case .projects: ProjectsView(m: m, tools: m.tools)
            case .search: SearchView(m: m, clips: m.clips)
            }
        }.panelCard()
    }
}

struct SearchView: View {
    @ObservedObject var m: Model
    @ObservedObject var clips: ClipStore
    @State private var query = ""
    @FocusState private var focus: Bool
    func match(_ text: String) -> Bool { query.isEmpty || text.localizedCaseInsensitiveContains(query) }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField(tr("Найти задачу, проект, приложение…"), text: $query).textFieldStyle(.roundedBorder).focused(
                $focus
            ).onAppear { focus = true }
            ForEach(m.shelf.folders.filter { match($0) }, id: \.self) { path in
                Button {
                    m.choose(path)
                } label: {
                    Label(m.projectName(path), systemImage: "folder")
                }.help(path)
            }
            ForEach(m.shelf.tasks.filter { match($0.title + " " + $0.details.tag) }) { task in
                Button {
                    m.revealTask(task.id)
                } label: {
                    Label(task.title, systemImage: task.done ? "checkmark.circle" : "circle").lineLimit(2)
                }
            }
            ForEach(m.shelf.apps.filter { match(Shelf.label($0)) }, id: \.self) { path in
                Button {
                    m.open(path)
                } label: {
                    Label(Shelf.label(path), systemImage: "app")
                }
            }
            if m.shows(.clipboard) && clips.enabled && !query.isEmpty {
                ForEach(clips.history.filter { match($0.text ?? "") }) { entry in
                    Button {
                        clips.copy(entry, paste: false, model: m)
                        m.message = tr("Скопировано")
                    } label: {
                        Label(String((entry.text ?? "").prefix(120)), systemImage: "doc.on.clipboard").lineLimit(1)
                    }
                }
            }
        }
    }
}

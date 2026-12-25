import SwiftUI

struct ToolWidget: View {
    @ObservedObject var m: Model
    @ObservedObject var store: ToolStore
    let section: SectionID
    let size: WidgetSize
    let tint: Color
    @State private var config = false
    @State private var host = ""
    @State private var addingSite = false
    @State private var choosingFolder = false
    @State private var linkPath = ""
    @State private var addedHost = ""
    @FocusState private var editingHost: Bool
    @State private var expanded = false
    private var paths: [String] { m.shelf.folders }
    var busy: Bool { store.fetching.contains(section) }
    private var rowKeys: [String] {
        switch section {
        case .git:
            if let path = m.workspace.selected { return [path] }
            return paths
        case .web: return store.endpoints.hosts
        case .ssh: return store.favoriteAliases
        default: return []
        }
    }

    private var rowLimit: Int {
        switch section {
        case .ssh: return .max
        case .devices: return size.pick(2, 5, .max)
        default: return size.pick(2, 6, .max)
        }
    }

    private var lastCheck: Date? {
        switch section {
        case .ssh: return store.servers.values.map(\.checked).max()
        case .web: return store.sites.values.map(\.checked).max()
        default: return nil
        }
    }

    var body: some View {
        let keys = rowKeys
        let count = section == .devices ? store.devices.count : keys.count
        VStack(spacing: 5) {
            HStack(spacing: 7) {
                Image(systemName: section.symbol).foregroundStyle(tint)
                Text(section.label).fontWeight(.semibold)
                Spacer()
                if (section == .web && !store.endpoints.monitor) || (section == .ssh && !store.endpoints.sshMonitor) {
                    Image(systemName: "pause.fill").font(.caption).help(tr("Только ручная проверка"))
                }
                if let date = lastCheck {
                    Text(date, style: .time).font(.caption).foregroundStyle(.secondary)
                }
                if count > 0 || section == .devices {
                    Button {
                        store.reload(section, paths: paths, force: true)
                    } label: {
                        Image(systemName: busy ? "ellipsis" : "arrow.clockwise").frame(width: 23, height: 22)
                    }.help(section == .git ? tr("Обновить локальные данные Git без запроса к серверу") : tr("Обновить"))
                        .disabled(busy)
                }
                if section != .devices {
                    Button {
                        config.toggle()
                    } label: {
                        Image(systemName: count == 0 ? "plus.circle" : "slider.horizontal.3").frame(
                            width: 23, height: 22)
                    }.help(tr("Настроить")).popover(isPresented: $config) {
                        setup.padding(14).frame(width: section == .git ? 332 : 300).preferredColorScheme(.dark)
                    }.onChange(of: config) { _, value in
                        m.modal = value || choosingFolder
                        if !value && !choosingFolder {
                            addedHost = ""
                            linkPath = ""
                            addingSite = false
                        }
                    }.onDisappear { if config { m.modal = false } }
                }
            }
            rows(keys: keys, limit: expanded ? count : rowLimit)
            if count > rowLimit {
                Button(expanded ? tr("Свернуть список") : tr("Ещё %@", String(count - rowLimit))) {
                    expanded.toggle()
                }
                .font(.caption).foregroundStyle(tint)
            }
        }.padding(.horizontal, 11).padding(.vertical, size.pick(6, 9, 12))
            .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
            .onAppear { if m.visible { store.reload(section, paths: paths) } }
    }

    private func addSite() {
        let project = paths.contains(linkPath) ? linkPath : nil
        guard let key = store.endpoints.addSite(host, project: project) else { return }
        if section == .git { addedHost = key }
        host = ""
        addingSite = false
        linkPath = ""
        store.reload(.web, force: true)
    }

    @ViewBuilder private var siteEntry: some View {
        HStack {
            TextField(tr("Домен или URL с путём"), text: $host).focused($editingHost).onSubmit { addSite() }
            Button(tr("Добавить")) { addSite() }
                .disabled(SiteProbe.endpoint(host).map { store.endpoints.hosts.contains($0) } ?? true)
        }
        if !host.isEmpty {
            if let key = SiteProbe.endpoint(host) {
                if store.endpoints.hosts.contains(key) { Text(tr("Уже есть в списке")).font(.caption) }
            } else {
                Text(tr("Укажи домен или HTTPS-адрес без пароля, ? и #")).font(.caption).foregroundStyle(
                    .orange)
            }
        }
    }

    private func chooseProject() {
        let previous = paths
        choosingFolder = true
        m.select(app: false)
        // The system folder picker can dismiss the transient popover.
        choosingFolder = false
        config = true
        m.modal = true
        guard paths != previous else { return }
        expanded = true
        store.reload(.git, paths: paths)
    }

    @ViewBuilder private var projectActions: some View {
        HStack {
            Button(action: chooseProject) {
                Label(tr("Добавить проект"), systemImage: "plus").frame(maxWidth: .infinity)
            }
            Button {
                addingSite.toggle()
                addedHost = ""
                host = ""
                linkPath = ""
            } label: {
                Label(addingSite ? tr("Отмена") : tr("Добавить сайт"), systemImage: addingSite ? "xmark" : "plus")
                    .frame(maxWidth: .infinity)
            }
        }
        if addingSite {
            if !paths.isEmpty {
                Picker(tr("Проект"), selection: $linkPath) {
                    Text(tr("Без привязки")).tag("")
                    ForEach(paths, id: \.self) { path in Text(Shelf.label(path)).tag(path) }
                }
            }
            siteEntry.onAppear { editingHost = true }
        } else if !addedHost.isEmpty {
            Label(tr("Сайт добавлен · %@", addedHost), systemImage: "checkmark.circle")
                .font(.caption).lineLimit(1).truncationMode(.middle)
        }
    }

    private var setup: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(section.label).font(.headline)
                Spacer()
                Button(tr("Готово")) { config = false }
            }
            if section == .ssh {
                Toggle(tr("Проверять SSH-порты каждые 5 минут"), isOn: $store.endpoints.sshMonitor)
                Text(tr("Без входа на сервер. Время подключения по TCP.")).font(.caption).foregroundStyle(.secondary)
            }
            if section == .git {
                Text(
                    tr(
                        "Изменения ещё не вошли в коммит. Коммиты к отправке есть только локально, к получению — только в удалённой ветке по данным последней синхронизации Git."
                    )
                ).font(.caption).fixedSize(horizontal: false, vertical: true)
                projectActions
                if !paths.isEmpty { Text(tr("Связанные сайты")).fontWeight(.medium) }
            }
            if section == .web {
                Toggle(tr("Проверять каждые 5 минут"), isOn: $store.endpoints.monitor)
                siteEntry
            }
            if section == .web || section == .ssh {
                Toggle(
                    tr("Уведомлять о сбоях и восстановлении"),
                    isOn: section == .web ? $store.notifyWeb : $store.notifySSH
                )
                .disabled(section == .web ? !store.endpoints.monitor : !store.endpoints.sshMonitor)
                .onChange(of: section == .web ? store.notifyWeb : store.notifySSH) { _, enabled in
                    if enabled {
                        m.alerts.sync(m.shelf.tasks, ask: true)
                        store.reload(section, force: true)
                    }
                }
                Text(
                    tr(
                        "При сбое проверим ещё раз через 20 секунд. Один пуш на сбой, после восстановления — тихий баннер."
                    )
                )
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                AlertAccessForMonitor(alerts: m.alerts)
            }
            if section == .git {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 9) {
                            projectLinks
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(height: CGFloat(min(7, paths.count)) * 29)
                    .onChange(of: paths, initial: true) { _, folders in
                        if expanded, let last = folders.last { proxy.scrollTo(last, anchor: .bottom) }
                    }
                }
            } else {
                otherSettings
            }
        }.buttonStyle(.bordered).controlSize(.small)
    }

    private var projectLinks: some View {
        ForEach(paths, id: \.self) { path in
            let name = m.projectName(path)
            Picker(
                name,
                selection: Binding(
                    get: { store.endpoints.links[path] ?? "" },
                    set: { store.endpoints.links[path] = $0.isEmpty ? nil : $0 })
            ) {
                Text(tr("Без сайта")).tag("")
                ForEach(store.endpoints.hosts, id: \.self) { Text($0).tag($0) }
            }.id(path)
        }
    }

    private var otherSettings: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 9) {
                if section == .ssh {
                    ForEach(store.aliases, id: \.self) { key in
                        Toggle(
                            key,
                            isOn: Binding(
                                get: { store.endpoints.favorites.contains(key) },
                                set: { enabled in
                                    if enabled {
                                        store.endpoints.favorites.append(key)
                                    } else {
                                        store.endpoints.favorites.removeAll { $0 == key }
                                    }
                                }))
                    }
                } else {
                    ForEach(store.endpoints.hosts, id: \.self) { key in
                        HStack {
                            Text(SiteProbe.label(key)).lineLimit(1).truncationMode(.middle).help(key)
                            Spacer()
                            Button(tr("Убрать")) {
                                store.endpoints.hosts.removeAll { $0 == key }
                                store.endpoints.links = store.endpoints.links.filter { $0.value != key }
                            }
                        }
                    }
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.frame(height: 182)
    }
}

private struct AlertAccessForMonitor: View {
    @ObservedObject var alerts: TaskAlerts
    var body: some View {
        if alerts.state != .ready {
            Button(tr("Разрешить уведомления в macOS")) { alerts.manage() }
        }
    }
}

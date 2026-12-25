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
    private var busy: Bool { store.fetching.contains(section) }
    private var data: [String] {
        switch section {
        case .git:
            if let path = m.workspace.selected { return [path] }
            return paths
        case .web: return store.endpoints.hosts
        case .devices: return store.devices.indices.map(String.init)
        default: return store.endpoints.favorites.filter(store.aliases.contains)
        }
    }
    private var count: Int {
        section == .ssh ? Int.max : size.pick(2, section == .git || section == .web ? 6 : 5, Int.max)
    }

    // Share the full width of each row. In compact mode finish four items as 2 + 2.
    static func sshRows(_ keys: [String], size: WidgetSize) -> [[String]] {
        var remaining = keys[...]
        var rows = [[String]]()
        while !remaining.isEmpty {
            let width = size.pick(remaining.count == 4 ? 2 : 3, 2, 1)
            rows.append(Array(remaining.prefix(width)))
            remaining = remaining.dropFirst(width)
        }
        return rows
    }

    var body: some View {
        VStack(spacing: 5) {
            HStack(spacing: 7) {
                Image(systemName: section.symbol).foregroundStyle(tint)
                Text(section.label).fontWeight(.semibold)
                Spacer()
                if (section == .web && !store.endpoints.monitor) || (section == .ssh && !store.endpoints.sshMonitor) {
                    Image(systemName: "pause.fill").font(.caption).help(tr("Только ручная проверка"))
                }
                if section == .ssh, let date = store.servers.values.map(\.checked).max() {
                    Text(date, style: .time).font(.caption).foregroundStyle(.secondary)
                }
                if section == .web, let date = store.sites.values.map(\.checked).max() {
                    Text(date, style: .time).font(.caption).foregroundStyle(.secondary)
                }
                if !data.isEmpty || section == .devices {
                    Button {
                        store.reload(section, paths: paths, force: true)
                    } label: {
                        Image(systemName: busy ? "ellipsis" : "arrow.clockwise").frame(width: 23, height: 22)
                    }.help(section == .git ? tr("Обновить локальные данные Git без запроса к серверу") : tr("Обновить"))
                        .disabled(
                            busy)
                }
                if section != .devices {
                    Button {
                        config.toggle()
                    } label: {
                        Image(systemName: data.isEmpty ? "plus.circle" : "slider.horizontal.3").frame(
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
            if data.isEmpty && section == .devices {
                Text(
                    busy
                        ? tr("Обновляю…")
                        : section == .devices
                            ? tr("Нет подключённых устройств")
                            : tr("Настрой список через ползунки")
                )
                .font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
            }
            if section == .ssh {
                ForEach(Self.sshRows(data, size: size), id: \.self) { row in
                    HStack(spacing: 6) {
                        ForEach(row, id: \.self) { key in
                            ssh(key).frame(minWidth: 0, maxWidth: .infinity)
                        }
                    }
                }
            } else {
                ForEach(data.prefix(expanded ? data.count : count), id: \.self) { key in
                    switch section {
                    case .git: repo(key)
                    case .web: site(key)
                    case .devices:
                        if let index = Int(key), store.devices.indices.contains(index) { device(store.devices[index]) }
                    default: EmptyView()
                    }
                }
            }
            if data.count > count {
                Button(expanded ? tr("Свернуть список") : tr("Ещё %@", String(data.count - count))) {
                    expanded.toggle()
                }
                .font(.caption).foregroundStyle(tint)
            }
        }.padding(.horizontal, 11).padding(.vertical, size.pick(6, 9, 12))
            .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
            .onAppear { if m.visible { store.reload(section, paths: paths) } }
    }
    private func indicator(_ status: SiteStatus?) -> some View {
        Circle().fill(status.map { $0.up ? (($0.days ?? 99) <= 7 ? Color.orange : tint) : Color.red } ?? Color.gray)
            .frame(width: 7, height: 7)
    }
    private func repo(_ path: String) -> some View {
        let repo = store.repos[path]
        let name = m.projectName(path)
        let host = m.shows(.web) ? store.endpoints.links[path] : nil
        let status = host.flatMap { store.sites[$0] }
        let alias = m.workspace.projects[path]?.ssh ?? Shelf.label(path)
        let ssh = m.shows(.ssh) ? store.servers[alias] : nil
        let service: (label: String, color: Color, detail: String)? = {
            if let host {
                let kind = host.hasPrefix("pwa:") ? "PWA" : (host.hasPrefix("api.") ? "API" : tr("Сайт"))
                guard let status else { return (tr("%@ · нет данных", kind), .secondary, host) }
                let detail = tr("%@ · HTTP %@ · %@ мс", host, String(status.status), String(status.ms))
                if !status.up { return (tr("%@ · сбой", kind), .red, status.issue.map { tr($0) } ?? detail) }
                if let days = status.days, days <= 7 {
                    return (tr("TLS · %@ дн.", String(days)), .orange, tr("%@\nИстекает сертификат", detail))
                }
                return (tr("%@ доступен", kind), tint, detail)
            }
            if let ssh {
                return (
                    ssh.reachable ? tr("SSH доступен") : tr("SSH · сбой"), ssh.reachable ? tint : .red,
                    tr("Порт SSH · %@ · %@ мс", alias, String(ssh.ms))
                )
            }
            return nil
        }()
        let gitLabel = repo?.changesLabel ?? (busy ? tr("Проверка…") : tr("Нет Git"))
        let tooltip = [
            repo.map { tr("Ветка %@", $0.branch) }, repo?.commit,
            repo.map {
                $0.changes == 0 ? tr("Рабочая папка без изменений") : tr("Ещё не в коммите · %@", $0.changesLabel)
            },
            repo?.syncLabel, repo?.syncLabel == nil ? nil : tr("По данным последнего обновления удалённой ветки"),
            service?.detail,
        ].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n")
        return Button {
            m.open(path, editor: NSEvent.modifierFlags.contains(.option))
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(name).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 0)
                    Text(gitLabel).font(.system(size: 11, weight: .medium))
                        .foregroundStyle(repo == nil ? Color.secondary : (repo?.changes == 0 ? tint : Hue.gold.color))
                        .fixedSize()
                    if let service {
                        Text(service.label).font(.system(size: 10.5, weight: .medium)).foregroundStyle(service.color)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(service.color.opacity(0.11), in: Capsule()).fixedSize()
                    }
                }
                if let repo {
                    if let sync = repo.syncLabel {
                        Text(sync).font(.system(size: 11)).foregroundStyle(.white.opacity(0.8))
                            .lineLimit(1).minimumScaleFactor(0.85)
                    }
                    if size == .large {
                        Text(tr("Ветка ") + repo.branch).font(.system(size: 10.5, design: .monospaced)).lineLimit(1)
                            .truncationMode(.middle)
                        if !repo.commit.isEmpty {
                            Text(repo.commit).foregroundStyle(.secondary).font(.caption).lineLimit(1)
                        }
                    }
                }
            }.font(.system(size: 12)).monospacedDigit().padding(.vertical, 3)
        }.help(tooltip).contextMenu { Button(tr("Выбрать проект")) { m.choose(path) } }
    }
    private func site(_ host: String) -> some View {
        let state = store.sites[host]
        return Button {
            if let url = SiteProbe.address(host) { NSWorkspace.shared.open(url) }
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    indicator(state)
                    Text(SiteProbe.label(host)).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 0)
                    if let s = state {
                        Text(s.issue != nil || s.status == 0 ? tr("Сбой") : String(s.status)).foregroundStyle(
                            s.up ? tint : .orange)
                        if s.status > 0 && s.issue == nil {
                            Text(tr("%@ мс", String(s.ms))).foregroundStyle(.secondary)
                        }
                        if size != .small {
                            Label(s.days.map { tr("%@ д", String($0)) } ?? "—", systemImage: "lock.fill")
                                .foregroundStyle((s.days ?? 0) <= 14 ? Color.orange : .white.opacity(0.78))
                        }
                    } else {
                        Text("…")
                    }
                }
                if let issue = state?.issue { Text(tr(issue)).font(.caption).foregroundStyle(.orange) }
                if size == .large {
                    Text(
                        state?.expiry.map {
                            tr("Сертификат до ")
                                + $0.formatted(
                                    .dateTime.day().month(.twoDigits).year().locale(Localization.shared.locale))
                        }
                            ?? tr("Срок сертификата неизвестен")
                    )
                    .font(.caption).foregroundStyle(.secondary)
                }
            }.font(.system(size: 11.5, weight: .medium)).monospacedDigit().padding(.vertical, 3)
        }.help(
            host + "\n"
                + (state?.expiry.map { tr("TLS до ") + $0.formatted(.dateTime.locale(Localization.shared.locale)) }
                    ?? tr("Проверка HTTPS")))
    }
    private func ssh(_ key: String) -> some View {
        let status = store.servers[key]
        let result = status.map { $0.reachable ? tr("%@ мс", String($0.ms)) : tr("Нет связи") } ?? (busy ? "…" : "—")
        return Button {
            do {
                try LocalTools.connect(key)
                m.hide()
            } catch { m.message = tr("Проверь профиль SSH и Terminal") }
        } label: {
            HStack(spacing: 5) {
                Circle().fill(status.map { $0.reachable ? tint : Color.red } ?? Color.gray)
                    .frame(width: 6, height: 6)
                Text(key).font(.system(size: size == .large ? 12.5 : 11.5, weight: .medium))
                    .lineLimit(1).truncationMode(.middle).minimumScaleFactor(0.9)
                if size != .small {
                    Spacer(minLength: 0)
                    Text(result).font(.system(size: size == .large ? 11.5 : 10.5, weight: .medium))
                        .monospacedDigit().foregroundStyle(
                            status?.reachable == false ? Color.red : Color.white.opacity(0.72)
                        )
                        .fixedSize()
                }
                if size == .large { Image(systemName: "arrow.up.right").font(.caption).foregroundStyle(.secondary) }
            }
            .padding(.horizontal, size.pick(5, 8, 10))
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: size.pick(24, 29, 35))
            .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 9))
        }.help("ssh " + key + " · TCP " + result)
            .accessibilityLabel("SSH " + key + ", " + result)
    }
    private func device(_ item: Accessory) -> some View {
        VStack(spacing: 3) {
            HStack(spacing: 5) {
                Image(systemName: item.symbol).foregroundStyle(tint)
                Text(item.name).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 1)
                Text(item.parts.isEmpty ? tr("Нет данных") : item.parts.joined(separator: "  "))
                    .foregroundStyle(item.parts.isEmpty ? Color.gray : tint).fixedSize()
            }.font(.system(size: size.pick(11, 12, 12.5))).monospacedDigit()
            if size == .large, let label = item.parts.first, let value = Double(label.filter(\.isNumber)) {
                ProgressView(value: value, total: 100).tint(value < 20 ? .orange : tint)
            }
        }.padding(.vertical, size.pick(0, 2, 4)).help(item.name)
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

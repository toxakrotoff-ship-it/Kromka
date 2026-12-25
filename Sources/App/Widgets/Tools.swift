import SwiftUI
import Network
import UserNotifications
import OSLog

struct Endpoints: Codable, Equatable {
    var hosts: [String] = []
    var favorites: [String] = []
    var links: [String: String] = [:]
    var monitor = true
    var sshMonitor = true
}

@MainActor final class ToolStore: ObservableObject {
    private let defaults: UserDefaults
    let monitor: ResourceMonitor
    @Published var notifyWeb: Bool { didSet { defaults.set(notifyWeb, forKey:"notify.web") } }
    @Published var notifySSH: Bool { didSet { defaults.set(notifySSH, forKey:"notify.ssh") } }
    func invalidateNetworkChecks() {
        webDate = .distantPast
        serverDate = .distantPast
    }
    @Published var endpoints: Endpoints {
        didSet {
            if let data = try? JSONEncoder().encode(endpoints) { defaults.set(data, forKey: "endpoints.v1") }
            if oldValue.favorites != endpoints.favorites || oldValue.sshMonitor != endpoints.sshMonitor {
                serverDate = .distantPast
                servers = servers.filter { endpoints.favorites.contains($0.key) }
            }
            sites = sites.filter { endpoints.hosts.contains($0.key) }
            if oldValue.hosts != endpoints.hosts || oldValue.monitor != endpoints.monitor { webDate = .distantPast }
        }
    }
    @Published var servers: [String: SSHHealth] = [:]
    private var serverDate = Date.distantPast
    var serverProblem: Bool { servers.values.contains { !$0.reachable } }
    @Published var repos: [String: RepoState] = [:]
    @Published var sites: [String: SiteStatus] = [:]
    @Published var devices: [Accessory] = []
    @Published var aliases: [String] = []
    @Published var fetching = Set<SectionID>()
    private var repoDate = Date.distantPast, deviceDate = Date.distantPast, webDate = Date.distantPast
    private var lastFolders = [String]()
    var problem: Bool { sites.values.contains { !$0.up || ($0.days ?? 99) <= 7 } }
    init(defaults: UserDefaults) {
        self.defaults = defaults
        monitor = ResourceMonitor(defaults)
        notifyWeb = defaults.object(forKey:"notify.web") as? Bool ?? true
        notifySSH = defaults.object(forKey:"notify.ssh") as? Bool ?? true
        endpoints = defaults.data(forKey: "endpoints.v1").flatMap { try? JSONDecoder().decode(Endpoints.self, from: $0) } ?? Endpoints()
        endpoints.hosts.removeAll { SiteProbe.endpoint($0) == nil }
        aliases = LocalTools.aliases()
    }
    func reload(_ key: SectionID, paths: [String] = [], force: Bool = false, recheck: [String]? = nil) {
        guard !fetching.contains(key) else { return }
        let now = Date()
        switch key {
        case .git:
            guard force || paths != lastFolders || now.timeIntervalSince(repoDate) > 60 else { return }
            lastFolders = paths; repoDate = now
            fetching.insert(key)
            Task {
                repos = await Task.detached(priority: .utility) {
                    var output = [String: RepoState]()
                    for path in paths { output[path] = LocalTools.repo(path) }
                    return output
                }.value
                fetching.remove(key)
            }
        case .devices:
            guard force || now.timeIntervalSince(deviceDate) > 45 else { return }
            deviceDate = now; fetching.insert(key)
            Task {
                devices = await Task.detached(priority: .utility) {
                    Accessory.parse(LocalTools.command("/usr/sbin/system_profiler",["SPBluetoothDataType","-json"]) ?? Data())
                }.value
                fetching.remove(key)
            }
        case .ssh:
            guard force || (endpoints.sshMonitor && now.timeIntervalSince(serverDate) >= 300) else { return }
            aliases = LocalTools.aliases()
            let keys = (recheck ?? endpoints.favorites).filter(aliases.contains)
            if recheck == nil { serverDate = now }
            fetching.insert(key)
            Task {
                await withTaskGroup(of: (String,SSHHealth?).self) { group in
                    for alias in keys { group.addTask { (alias, await ServerProbe.check(alias)) } }
                    for await (alias,status) in group where endpoints.favorites.contains(alias) { servers[alias] = status }
                }
                fetching.remove(key)
            }
        case .web:
            guard force || (endpoints.monitor && now.timeIntervalSince(webDate) >= 300) else { return }
            if recheck == nil { webDate = now }
            fetching.insert(key)
            let hosts = recheck ?? endpoints.hosts
            Task {
                await withTaskGroup(of: (String,SiteStatus).self) { group in
                    for domain in hosts { group.addTask { (domain, await SiteProbe.check(domain)) } }
                    for await (domain, status) in group where endpoints.hosts.contains(domain) { sites[domain] = status }
                }
                fetching.remove(key)
                if recheck == nil && endpoints.hosts != hosts && endpoints.monitor { reload(.web, force: true) }
            }
        default: break
        }
    }
}

struct ToolWidget: View {
    @ObservedObject var m: Model
    @ObservedObject var store: ToolStore
    let section: SectionID
    let size: WidgetSize
    let tint: Color
    @State private var config = false
    @State private var host = ""
    @State private var expanded = false
    private var paths: [String] { m.shelf.folders }
    private var busy: Bool { store.fetching.contains(section) }
    private var data: [String] {
        switch section {
        case .git: return paths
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
                if (section == .web && !store.endpoints.monitor) || (section == .ssh && !store.endpoints.sshMonitor) { Image(systemName:"pause.fill").font(.caption).help("Только ручная проверка") }
                if section == .ssh, let date = store.servers.values.map(\.checked).max() {
                    Text(date,style:.time).font(.caption).foregroundStyle(.secondary)
                }
                if section == .web, let date = store.sites.values.map(\.checked).max() {
                    Text(date, style: .time).font(.caption).foregroundStyle(.secondary)
                }
                Button { store.reload(section, paths: paths, force: true) } label: {
                    Image(systemName: busy ? "ellipsis" : "arrow.clockwise").frame(width: 23, height: 22)
                }.help(section == .git ? "Обновить локальные данные Git без запроса к серверу" : "Обновить").disabled(busy)
                if section != .devices {
                    Button { config.toggle() } label: {
                        Image(systemName: "slider.horizontal.3").frame(width: 23, height: 22)
                    }.help("Настроить").popover(isPresented: $config) {
                        setup.padding(14).frame(width: 300).preferredColorScheme(.dark)
                    }.onChange(of: config) { _, value in m.modal = value }
                    .onDisappear { if config { m.modal = false } }
                }
            }
            if data.isEmpty {
                Text(busy ? "Обновляю…" : section == .devices ? "Нет подключённых устройств" : section == .git ? "Добавь папку на главном экране" : "Настрой список через ползунки")
                    .font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
            }
            if section == .ssh {
                ForEach(Self.sshRows(data, size:size), id: \.self) { row in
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
                Button(expanded ? "Свернуть список" : "Ещё \(data.count - count)") { expanded.toggle() }
                    .font(.caption).foregroundStyle(tint)
            }
        }.padding(.horizontal, 11).padding(.vertical, size.pick(6, 9, 12))
            .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
            .onAppear { if m.visible { store.reload(section, paths: paths) } }
    }
    private func indicator(_ status: SiteStatus?) -> some View {
        Circle().fill(status.map { $0.up ? (($0.days ?? 99) <= 7 ? Color.orange : tint) : Color.red } ?? Color.gray)
            .frame(width: 7,height: 7)
    }
    private func repo(_ path: String) -> some View {
        let repo = store.repos[path]
        let name = Shelf.label(path)
        let host = store.endpoints.links[name]
        let status = host.flatMap { store.sites[$0] }
        let ssh = m.shows(.ssh) ? store.servers[name] : nil
        let service: (label: String, color: Color, detail: String)? = {
            if let host {
                let kind = host.hasPrefix("pwa:") ? "PWA" : (host.hasPrefix("api.") ? "API" : "Сайт")
                guard let status else { return ("\(kind) · нет данных", .secondary, host) }
                let detail = "\(host) · HTTP \(status.status) · \(status.ms) мс"
                if !status.up { return ("\(kind) · сбой", .red, status.issue ?? detail) }
                if let days = status.days, days <= 7 {
                    return ("TLS · \(days) дн.", .orange, "\(detail)\nИстекает сертификат")
                }
                return ("\(kind) доступен", tint, detail)
            }
            if let ssh {
                return (ssh.reachable ? "SSH доступен" : "SSH · сбой", ssh.reachable ? tint : .red,
                        "Порт SSH · \(name) · \(ssh.ms) мс")
            }
            return nil
        }()
        let gitLabel = repo?.changesLabel ?? (busy ? "Проверка…" : "Нет Git")
        let tooltip = [repo.map { "Ветка \($0.branch)" }, repo?.commit,
                       repo.map { $0.changes == 0 ? "Рабочая папка без изменений" : "Ещё не в коммите · \($0.changesLabel)" },
                       repo?.syncLabel, repo?.syncLabel == nil ? nil : "По данным последнего обновления удалённой ветки",
                       service?.detail].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator:"\n")
        return Button { m.open(path, editor: NSEvent.modifierFlags.contains(.option)) } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(name).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 0)
                    Text(gitLabel).font(.system(size:11, weight:.medium))
                        .foregroundStyle(repo == nil ? Color.secondary : (repo?.changes == 0 ? tint : Hue.gold.color))
                        .fixedSize()
                    if let service {
                        Text(service.label).font(.system(size:10.5,weight:.medium)).foregroundStyle(service.color)
                            .padding(.horizontal,6).padding(.vertical,2)
                            .background(service.color.opacity(0.11),in:Capsule()).fixedSize()
                    }
                }
                if let repo {
                    if let sync = repo.syncLabel {
                        Text(sync).font(.system(size:11)).foregroundStyle(.white.opacity(0.8))
                            .lineLimit(1).minimumScaleFactor(0.85)
                    }
                    if size == .large {
                        Text("Ветка " + repo.branch).font(.system(size:10.5,design:.monospaced)).lineLimit(1).truncationMode(.middle)
                        if !repo.commit.isEmpty { Text(repo.commit).foregroundStyle(.secondary).font(.caption).lineLimit(1) }
                    }
                }
            }.font(.system(size:12)).monospacedDigit().padding(.vertical,3)
        }.help(tooltip)
    }
    private func site(_ host: String) -> some View {
        let state = store.sites[host]
        return Button { if let url = SiteProbe.address(host) { NSWorkspace.shared.open(url) } } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    indicator(state)
                    Text(SiteProbe.label(host)).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 0)
                    if let s = state {
                        Text(s.issue != nil || s.status == 0 ? "Сбой" : String(s.status)).foregroundStyle(s.up ? tint : .orange)
                        if s.status > 0 && s.issue == nil { Text("\(s.ms) мс").foregroundStyle(.secondary) }
                        if size != .small {
                            Label(s.days.map { "\($0) д" } ?? "—", systemImage: "lock.fill")
                                .foregroundStyle((s.days ?? 0) <= 14 ? Color.orange : .white.opacity(0.78))
                        }
                    } else { Text("…") }
                }
                if let issue = state?.issue { Text(issue).font(.caption).foregroundStyle(.orange) }
                if size == .large {
                    Text(state?.expiry.map { "Сертификат до " + $0.formatted(date: .numeric, time: .omitted) } ?? "Срок сертификата неизвестен")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }.font(.system(size: 11.5, weight: .medium)).monospacedDigit().padding(.vertical, 3)
        }.help(host + "\n" + (state?.expiry.map { "TLS до " + $0.formatted() } ?? "Проверка HTTPS"))
    }
    private func ssh(_ key: String) -> some View {
        let status = store.servers[key]
        let result = status.map { $0.reachable ? "\($0.ms) мс" : "Нет связи" } ?? (busy ? "…" : "—")
        return Button {
            do { try LocalTools.connect(key); m.hide() }
            catch { m.message = "Проверь профиль SSH и Terminal" }
        } label: {
            HStack(spacing: 5) {
                Circle().fill(status.map { $0.reachable ? tint : Color.red } ?? Color.gray)
                    .frame(width: 6, height: 6)
                Text(key).font(.system(size:size == .large ? 12.5 : 11.5,weight:.medium))
                    .lineLimit(1).truncationMode(.middle).minimumScaleFactor(0.9)
                if size != .small {
                    Spacer(minLength: 0)
                    Text(result).font(.system(size:size == .large ? 11.5 : 10.5,weight:.medium))
                        .monospacedDigit().foregroundStyle(status?.reachable == false ? Color.red : Color.white.opacity(0.72))
                        .fixedSize()
                }
                if size == .large { Image(systemName:"arrow.up.right").font(.caption).foregroundStyle(.secondary) }
            }
            .padding(.horizontal,size.pick(5,8,10))
            .frame(minWidth:0,maxWidth:.infinity,minHeight:size.pick(24,29,35))
            .background(.white.opacity(0.07),in:RoundedRectangle(cornerRadius:9))
        }.help("ssh " + key + " · TCP " + result)
            .accessibilityLabel("SSH " + key + ", " + result)
    }
    private func device(_ item: Accessory) -> some View {
        VStack(spacing: 3) {
            HStack(spacing: 5) {
                Image(systemName: item.symbol).foregroundStyle(tint)
                Text(item.name).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 1)
                Text(item.parts.isEmpty ? "Нет данных" : item.parts.joined(separator: "  "))
                    .foregroundStyle(item.parts.isEmpty ? Color.gray : tint).fixedSize()
            }.font(.system(size: size.pick(11,12,12.5))).monospacedDigit()
            if size == .large, let label = item.parts.first, let value = Double(label.filter(\.isNumber)) {
                ProgressView(value: value, total: 100).tint(value < 20 ? .orange : tint)
            }
        }.padding(.vertical, size.pick(0,2,4)).help(item.name)
    }
    private func addSite() {
        guard let key = SiteProbe.endpoint(host), !store.endpoints.hosts.contains(key) else { return }
        store.endpoints.hosts.append(key)
        host = ""
        store.reload(.web,force:true)
    }
    private var setup: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack { Text(section.label).font(.headline); Spacer(); Button("Готово") { config = false } }
            if section == .ssh {
                Toggle("Проверять SSH-порты каждые 5 минут",isOn:$store.endpoints.sshMonitor)
                Text("Без входа на сервер. Время подключения по TCP.").font(.caption).foregroundStyle(.secondary)
            }
            if section == .git {
                Text("Изменения ещё не вошли в коммит. Коммиты к отправке есть только локально, к получению — только в удалённой ветке по данным последней синхронизации Git.").font(.caption).fixedSize(horizontal:false,vertical:true)
                Text("Связанные сайты").fontWeight(.medium)
            }
            if section == .web {
                Toggle("Проверять каждые 5 минут", isOn: $store.endpoints.monitor)
                HStack {
                    TextField("Домен или URL с путём", text: $host).onSubmit { addSite() }
                    Button("Добавить") { addSite() }
                        .disabled(SiteProbe.endpoint(host).map { store.endpoints.hosts.contains($0) } ?? true)
                }
                if !host.isEmpty {
                    if let key = SiteProbe.endpoint(host) {
                        if store.endpoints.hosts.contains(key) { Text("Уже есть в списке").font(.caption) }
                    } else {
                        Text("Укажи домен или HTTPS-адрес без пароля, ? и #").font(.caption).foregroundStyle(.orange)
                    }
                }
            }
            if section == .web || section == .ssh {
                Toggle("Уведомлять о сбоях и восстановлении",isOn:section == .web ? $store.notifyWeb : $store.notifySSH)
                    .disabled(section == .web ? !store.endpoints.monitor : !store.endpoints.sshMonitor)
                    .onChange(of: section == .web ? store.notifyWeb : store.notifySSH) { _,enabled in
                        if enabled { m.alerts.sync(m.shelf.tasks,ask:true); store.reload(section,force:true) }
                    }
                Text("При сбое проверим ещё раз через 20 секунд. Один пуш на сбой, после восстановления — тихий баннер.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                AlertAccessForMonitor(alerts:m.alerts)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 9) {
                    if section == .git {
                        ForEach(paths, id: \.self) { path in
                            let name = Shelf.label(path)
                            Picker(name, selection: Binding(get: { store.endpoints.links[name] ?? "" }, set: { store.endpoints.links[name] = $0.isEmpty ? nil : $0 })) {
                                Text("Без сайта").tag("")
                                ForEach(store.endpoints.hosts, id: \.self) { Text($0).tag($0) }
                            }
                        }
                    } else if section == .ssh {
                        ForEach(store.aliases, id: \.self) { key in
                            Toggle(key, isOn: Binding(get: { store.endpoints.favorites.contains(key) }, set: { enabled in
                                if enabled { store.endpoints.favorites.append(key) } else { store.endpoints.favorites.removeAll { $0 == key } }
                            }))
                        }
                    } else {
                        ForEach(store.endpoints.hosts, id: \.self) { key in
                            HStack {
                                Text(SiteProbe.label(key)).lineLimit(1).truncationMode(.middle).help(key); Spacer()
                                Button("Убрать") {
                                    store.endpoints.hosts.removeAll { $0 == key }
                                    store.endpoints.links = store.endpoints.links.filter { $0.value != key }
                                }
                            }
                        }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.frame(height: 182)
        }.buttonStyle(.bordered).controlSize(.small)
    }
}

private struct AlertAccessForMonitor: View {
    @ObservedObject var alerts: TaskAlerts
    var body: some View {
        if alerts.state != .ready {
            Button("Разрешить уведомления в macOS") { alerts.manage() }
        }
    }
}


@MainActor final class ResourceMonitor {
    private static let key = "outages.announced.v1"
    private let defaults: UserDefaults
    private var tracker = OutageTracker()
    private let network = NWPathMonitor()
    #if QA
    private(set) var captured: [UNNotificationRequest] = []
    private var online = true
    #else
    private var online = false
    #endif
    private var initialized = false
    private var validSince = Date.distantPast
    private var retryDelivery = Date.distantPast
    private var posting = false
    private let logger = Logger(subsystem:"local.krotov.Kromka",category:"availability")

    init(_ defaults: UserDefaults) {
        self.defaults = defaults
        tracker.announced = Set(defaults.stringArray(forKey:Self.key) ?? [])
    }
    func start(_ store: ToolStore) {
        network.pathUpdateHandler = { [weak self,weak store] path in
            let ok = path.status == .satisfied
            Task { @MainActor in
                guard let self, let store, !self.initialized || ok != self.online else { return }
                if !self.initialized && ok { self.initialized = true; self.online = true; return }
                self.initialized = true
                self.online = ok
                self.tracker.discardSamples()
                self.validSince = Date()
                if ok { store.invalidateNetworkChecks() }
            }
        }
        network.start(queue: DispatchQueue(label:"local.krotov.Kromka.network"))
    }
    private func save() { defaults.set(tracker.announced.sorted(),forKey:Self.key) }

    func tick(_ store: ToolStore, web: Bool, ssh: Bool, now: Date = Date()) {
        guard !posting else { return }
        let hosts = web && store.notifyWeb && store.endpoints.monitor ? store.endpoints.hosts : []
        let aliases = ssh && store.notifySSH && store.endpoints.sshMonitor ? store.endpoints.favorites.filter(store.aliases.contains) : []
        let previous = tracker.announced
        tracker.keep(Set(hosts.map { "web:" + $0 } + aliases.map { "ssh:" + $0 }))
        if tracker.announced != previous { save() }
        guard online, !store.fetching.contains(.web), !store.fetching.contains(.ssh) else { return }
        for host in hosts {
            if let status = store.sites[host], status.checked >= validSince {
                tracker.observe(.web(host,status),now:now)
            }
        }
        for alias in aliases {
            if let state = store.servers[alias], state.checked >= validSince {
                tracker.observe(.ssh(alias,state),now:now)
            }
        }
        let due = tracker.pending.filter { $0.value <= now }
        let webRetry = hosts.filter { due["web:" + $0] != nil }
        let sshRetry = aliases.filter { store.servers[$0] != nil && due["ssh:" + $0] != nil }
        if !webRetry.isEmpty { store.reload(.web,force:true,recheck:webRetry) }
        if !sshRetry.isEmpty { store.reload(.ssh,force:true,recheck:sshRetry) }
        let notices = tracker.notices
        guard !notices.isEmpty, now >= retryDelivery else { return }
        #if QA
        for notice in notices {
            captured.append(notice.request())
            tracker.accepted(notice)
        }
        #else
        posting = true
        Task {
            defer { posting = false }
            let center = UNUserNotificationCenter.current()
            let settings = await center.notificationSettings()
            guard online, settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else {
                retryDelivery = Date().addingTimeInterval(60)
                return
            }
            for notice in notices {
                do {
                    try await center.add(notice.request())
                    tracker.accepted(notice)
                    save()
                    logger.notice("Availability banner accepted, count \(notice.ids.count, privacy:.public)")
                } catch {
                    retryDelivery = Date().addingTimeInterval(60)
                    logger.error("Availability notification failed")
                }
            }
        }
        #endif
    }
}

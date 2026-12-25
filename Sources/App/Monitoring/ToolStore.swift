import SwiftUI

struct Endpoints: Codable, Equatable {
    var hosts: [String] = []
    var favorites: [String] = []
    var links: [String: String] = [:]
    var monitor = true
    var sshMonitor = true

    var resourceIDs: Set<String> {
        Set(hosts.map { "web:" + $0 } + favorites.map { "ssh:" + $0 })
    }

    mutating func addSite(_ input: String, project: String?) -> String? {
        guard let key = SiteProbe.endpoint(input), !hosts.contains(key) else { return nil }
        hosts.append(key)
        if let project { links[project] = key }
        return key
    }
}

@MainActor final class ToolStore: ObservableObject {
    private let defaults: UserDefaults
    let monitor: ResourceMonitor
    @Published var history: HealthLog { didSet { defaults.writeJSON(history, forKey: "health.v1") } }
    @Published var notifyWeb: Bool { didSet { defaults.set(notifyWeb, forKey: "notify.web") } }
    @Published var notifySSH: Bool { didSet { defaults.set(notifySSH, forKey: "notify.ssh") } }
    func migrateLinks(folders: [String]) {
        var mapped = endpoints.links
        for (key, host) in endpoints.links where !key.hasPrefix("/") {
            let options = folders.filter { Shelf.label($0) == key }
            if options.count == 1, let path = options.first, mapped[path] == nil {
                mapped[path] = host
                mapped.removeValue(forKey: key)
            }
        }
        if mapped != endpoints.links { endpoints.links = mapped }
    }
    func invalidateNetworkChecks() {
        webDate = .distantPast
        serverDate = .distantPast
    }
    @Published var endpoints: Endpoints {
        didSet {
            if oldValue.hosts != endpoints.hosts || oldValue.favorites != endpoints.favorites {
                history.retain(endpoints.resourceIDs)
            }
            defaults.writeJSON(endpoints, forKey: "endpoints.v1")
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
    var favoriteAliases: [String] { endpoints.favorites.filter(aliases.contains) }
    @Published var fetching = Set<SectionID>()
    private var repoDate = Date.distantPast, deviceDate = Date.distantPast, webDate = Date.distantPast
    private var lastFolders = [String]()
    var problem: Bool { sites.values.contains { !$0.up || ($0.days ?? 99) <= 7 } }
    init(defaults: UserDefaults) {
        self.defaults = defaults
        history = defaults.readJSON(HealthLog.self, forKey: "health.v1") ?? HealthLog()
        monitor = ResourceMonitor(defaults)
        notifyWeb = defaults.object(forKey: "notify.web") as? Bool ?? true
        notifySSH = defaults.object(forKey: "notify.ssh") as? Bool ?? true
        endpoints = defaults.readJSON(Endpoints.self, forKey: "endpoints.v1") ?? Endpoints()
        endpoints.hosts.removeAll { SiteProbe.endpoint($0) == nil }
        aliases = LocalTools.aliases()
    }
    func reload(_ key: SectionID, paths: [String] = [], force: Bool = false, recheck: [String]? = nil) {
        guard !fetching.contains(key) else { return }
        let now = Date()
        switch key {
        case .git:
            guard force || paths != lastFolders || now.timeIntervalSince(repoDate) > 60 else { return }
            lastFolders = paths
            repoDate = now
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
            deviceDate = now
            fetching.insert(key)
            Task {
                devices = await Task.detached(priority: .utility) {
                    Accessory.parse(
                        LocalTools.command("/usr/sbin/system_profiler", ["SPBluetoothDataType", "-json"]) ?? Data())
                }.value
                fetching.remove(key)
            }
        case .ssh:
            guard force || (endpoints.sshMonitor && now.timeIntervalSince(serverDate) >= 300) else { return }
            aliases = LocalTools.aliases()
            let keys = recheck?.filter(aliases.contains) ?? favoriteAliases
            if recheck == nil { serverDate = now }
            fetching.insert(key)
            Task {
                await withTaskGroup(of: (String, SSHHealth?).self) { group in
                    for alias in keys { group.addTask { (alias, await ServerProbe.check(alias)) } }
                    for await (alias, status) in group where endpoints.favorites.contains(alias) {
                        servers[alias] = status
                    }
                }
                fetching.remove(key)
            }
        case .web:
            guard force || (endpoints.monitor && now.timeIntervalSince(webDate) >= 300) else { return }
            if recheck == nil { webDate = now }
            fetching.insert(key)
            let hosts = recheck ?? endpoints.hosts
            Task {
                await withTaskGroup(of: (String, SiteStatus).self) { group in
                    for domain in hosts { group.addTask { (domain, await SiteProbe.check(domain)) } }
                    for await (domain, status) in group where endpoints.hosts.contains(domain) {
                        sites[domain] = status
                    }
                }
                fetching.remove(key)
                if recheck == nil && endpoints.hosts != hosts && endpoints.monitor { reload(.web, force: true) }
            }
        default: break
        }
    }
}

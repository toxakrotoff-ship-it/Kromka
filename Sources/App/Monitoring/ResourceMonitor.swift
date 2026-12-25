import Foundation
import Network
import OSLog
import UserNotifications

@MainActor final class ResourceMonitor {
    private static let key = "outages.announced.v1"
    private let defaults: UserDefaults
    private var tracker = OutageTracker()
    private var journal = OutageTracker()
    func confirmed(_ id: String) -> Bool { online && journal.announced.contains(id) }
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
    private let logger = Logger(subsystem: "local.krotov.Kromka", category: "availability")

    init(_ defaults: UserDefaults) {
        self.defaults = defaults
        journal.announced = Set(defaults.readJSON(HealthLog.self, forKey: "health.v1")?.active.keys.map { $0 } ?? [])
        tracker.announced = Set(defaults.stringArray(forKey: Self.key) ?? [])
    }
    func start(_ store: ToolStore) {
        network.pathUpdateHandler = { [weak self, weak store] path in
            let ok = path.status == .satisfied
            Task { @MainActor in
                guard let self, let store, !self.initialized || ok != self.online else { return }
                if !self.initialized && ok {
                    self.initialized = true
                    self.online = true
                    return
                }
                self.initialized = true
                self.online = ok
                self.tracker.discardSamples()
                self.journal.discardSamples()
                self.validSince = Date()
                if ok { store.invalidateNetworkChecks() }
            }
        }
        network.start(queue: DispatchQueue(label: "local.krotov.Kromka.network"))
    }
    private func save() { defaults.set(tracker.announced.sorted(), forKey: Self.key) }

    func tick(_ store: ToolStore, web: Bool, ssh: Bool, now: Date = Date()) {
        guard !posting else { return }
        let hosts = web && store.endpoints.monitor ? store.endpoints.hosts : []
        let aliases =
            ssh && store.endpoints.sshMonitor
            ? store.endpoints.favorites.filter(store.aliases.contains) : []
        let previous = tracker.announced
        let watched = hosts.map { "web:" + $0 }
        let ports = aliases.map { "ssh:" + $0 }
        journal.keep(Set(store.endpoints.hosts.map { "web:" + $0 } + store.endpoints.favorites.map { "ssh:" + $0 }))
        tracker.keep(Set((store.notifyWeb ? watched : []) + (store.notifySSH ? ports : [])))
        if tracker.announced != previous { save() }
        guard online, !store.fetching.contains(.web), !store.fetching.contains(.ssh) else { return }
        for host in hosts {
            if let status = store.sites[host], status.checked >= validSince {
                journal.observe(.web(host, status), now: now)
                if store.notifyWeb { tracker.observe(.web(host, status), now: now) }
            }
        }
        for alias in aliases {
            if let state = store.servers[alias], state.checked >= validSince {
                journal.observe(.ssh(alias, state), now: now)
                if store.notifySSH { tracker.observe(.ssh(alias, state), now: now) }
            }
        }
        for notice in journal.notices {
            store.history.record(notice, at: now)
            journal.accepted(notice)
        }
        let due = tracker.pending.merging(journal.pending, uniquingKeysWith: min).filter { $0.value <= now }
        let webRetry = hosts.filter { due["web:" + $0] != nil }
        let sshRetry = aliases.filter { store.servers[$0] != nil && due["ssh:" + $0] != nil }
        if !webRetry.isEmpty { store.reload(.web, force: true, recheck: webRetry) }
        if !sshRetry.isEmpty { store.reload(.ssh, force: true, recheck: sshRetry) }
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
                guard online,
                    settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
                else {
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

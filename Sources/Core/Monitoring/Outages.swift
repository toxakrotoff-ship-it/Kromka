import Foundation
import UserNotifications

struct ResourceCheck {
    let id: String
    let checked: Date
    let problem: String?

    static func web(_ host: String, _ result: SiteStatus) -> Self {
        let reason = result.issue ?? (result.status == 0 ? "нет ответа" : "HTTP \(result.status)")
        return Self(id: "web:" + host, checked: result.checked, problem: result.up ? nil : reason)
    }
    static func ssh(_ alias: String, _ result: SSHHealth) -> Self {
        Self(id: "ssh:" + alias, checked: result.checked, problem: result.reachable ? nil : "порт недоступен")
    }
    static func name(_ id: String) -> String {
        if id.hasPrefix("web:") { return SiteProbe.label(String(id.dropFirst(4))) }
        return id.hasPrefix("ssh:") ? "SSH · " + id.dropFirst(4) : String(id.dropFirst(4))
    }
}

struct ResourceNotice {
    static let prefix = "kromka.resource."
    let ids: [String]
    let reasons: [String: String]
    var down: Bool { !reasons.isEmpty }
    var section: SectionID { ids.contains(where: { $0.hasPrefix("web:") }) ? .web : .ssh }

    func request() -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        let names = ids.map(ResourceCheck.name)
        if ids.count == 1 {
            content.title = (down ? tr("Нет доступа · ") : tr("Снова доступен · ")) + names[0]
            content.body =
                reasons[ids[0]].map { tr("Две проверки подряд · ") + tr($0) } ?? tr("Проверка прошла успешно")
        } else {
            content.title = (down ? tr("Недоступны ресурсы · ") : tr("Доступ восстановлен · ")) + String(ids.count)
            content.body = names.joined(separator: ", ")
        }
        if down { content.sound = .default }
        content.threadIdentifier = "kromka.availability"
        content.userInfo = ["section": section.rawValue]
        return UNNotificationRequest(identifier: Self.prefix + UUID().uuidString, content: content, trigger: nil)
    }
}

// Commit only accepted banners. A cached red result is never a second check.
struct OutageTracker {
    static let delay: TimeInterval = 20
    var announced = Set<String>()
    private(set) var pending = [String: Date]()
    private var seen = [String: Date]()
    private var confirmed = [String: String]()
    private var recovered = Set<String>()

    mutating func discardSamples() {
        pending.removeAll()
        confirmed.removeAll()
        recovered.removeAll()
    }
    mutating func keep(_ enabled: Set<String>) {
        announced.formIntersection(enabled)
        confirmed = confirmed.filter { enabled.contains($0.key) }
        recovered.formIntersection(enabled)
        pending = pending.filter { enabled.contains($0.key) }
        seen = seen.filter { enabled.contains($0.key) }
    }
    mutating func observe(_ sample: ResourceCheck, now: Date) {
        let id = sample.id
        guard sample.checked > (seen[id] ?? .distantPast) else { return }
        seen[id] = sample.checked
        if let reason = sample.problem {
            recovered.remove(id)
            guard !announced.contains(id) else { return }
            if let earliest = pending[id] {
                guard sample.checked >= earliest else { return }
                pending[id] = nil
                confirmed[id] = reason
            } else if confirmed[id] != nil {
                confirmed[id] = reason
            } else {
                pending[id] = now.addingTimeInterval(Self.delay)
            }
        } else {
            pending[id] = nil
            confirmed[id] = nil
            if announced.contains(id) { recovered.insert(id) }
        }
    }
    var notices: [ResourceNotice] {
        var result = [ResourceNotice]()
        if !confirmed.isEmpty { result.append(ResourceNotice(ids: confirmed.keys.sorted(), reasons: confirmed)) }
        if !recovered.isEmpty { result.append(ResourceNotice(ids: recovered.sorted(), reasons: [:])) }
        return result
    }
    mutating func accepted(_ notice: ResourceNotice) {
        for id in notice.ids {
            if notice.down {
                announced.insert(id)
                confirmed[id] = nil
            } else {
                announced.remove(id)
                recovered.remove(id)
            }
        }
    }
}

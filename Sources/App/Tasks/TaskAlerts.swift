import AppKit
import OSLog
import SwiftUI
import UserNotifications

@MainActor final class TaskAlerts: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    enum State { case unknown, ready, blocked, failed }
    @Published private(set) var state: State = .unknown
    private let logger = Logger(subsystem: "local.krotov.Kromka", category: "reminders")
    private var worker: Task<Void, Never>?
    private var dirty = false
    private var prompt = false
    private var tasks: [Todo] = []
    private var outdated: Set<String> = []
    var revealResource: ((SectionID) -> Void)?
    var revealTask: ((UUID) -> Void)?
    var applyAction: ((AlertAction, UNNotificationRequest) -> Bool)?

    @objc func preview() {
        Task {
            let center = UNUserNotificationCenter.current()
            let settings = await center.notificationSettings()
            guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else {
                manage()
                return
            }
            do {
                try await center.add(TaskAlert.previewRequest())
                logger.notice("Preview accepted")
            } catch {
                logger.error("Preview failed")
            }
        }
    }

    func start(_ tasks: [Todo], prompt: Bool) {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.setNotificationCategories([AlertAction.category])
        sync(tasks, ask: prompt || !TaskAlert.upcoming(tasks, now: Date()).isEmpty)
    }

    func refreshLanguage() {
        UNUserNotificationCenter.current().setNotificationCategories([AlertAction.category])
        sync(tasks)
    }

    func sync(_ latest: [Todo], ask: Bool = false) {
        #if !QA
            if latest != tasks {
                let updated = Dictionary(latest.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
                for task in tasks where task.due != nil && updated[task.id] != task {
                    outdated.insert(TaskAlert.prefix + task.id.uuidString)
                }
                tasks = latest
            }
            prompt = prompt || ask
            dirty = true
            guard worker == nil else { return }
            worker = Task {
                while dirty {
                    dirty = false
                    let ask = prompt
                    prompt = false
                    await update(ask: ask)
                }
                worker = nil
            }
        #endif
    }

    func manage() {
        if state == .unknown || state == .failed {
            sync(tasks, ask: true)
            return
        }
        let url = URL(
            string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=local.krotov.Kromka")!
        NSWorkspace.shared.open(url)
    }

    private func update(ask: Bool) async {
        let center = UNUserNotificationCenter.current()
        var settings = await center.notificationSettings()
        if ask && settings.authorizationStatus == .notDetermined {
            do {
                _ = try await center.requestAuthorization(options: [.alert, .sound])
                settings = await center.notificationSettings()
            } catch {
                state = .failed
                logger.error("Unable to request permission")
                return
            }
        }
        let allowed = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
        let pending = await center.pendingNotificationRequests()
        let planned = allowed ? TaskAlert.upcoming(tasks, now: Date()) : []
        let wanted = Set(planned.map(\.id))
        let stale = pending.map(\.identifier).filter { $0.hasPrefix(TaskAlert.prefix) && !wanted.contains($0) }
        if !stale.isEmpty { center.removePendingNotificationRequests(withIdentifiers: stale) }
        if !outdated.isEmpty {
            center.removeDeliveredNotifications(withIdentifiers: Array(outdated))
            outdated.removeAll()
        }
        var failed = false
        var submitted = false
        for alert in planned {
            if dirty { return }
            if pending.contains(where: alert.matches) || alert.fire <= Date() { continue }
            do {
                try await center.add(alert.request())
                submitted = true
            } catch {
                center.removePendingNotificationRequests(withIdentifiers: [alert.id])
                failed = true
            }
        }
        if dirty { return }
        if submitted {
            let confirmed = await center.pendingNotificationRequests()
            guard !dirty else { return }
            if planned.contains(where: { $0.fire > Date() && !confirmed.contains(where: $0.matches) }) {
                failed = true
            }
        }
        let next: State
        if failed {
            next = .failed
        } else if allowed {
            next = .ready
        } else {
            next = settings.authorizationStatus == .denied ? .blocked : .unknown
        }
        if state != next { state = next }
        if ask || submitted || !stale.isEmpty {
            logger.notice(
                "Authorization \(settings.authorizationStatus.rawValue, privacy: .public), upcoming \(planned.count, privacy: .public), failed \(failed, privacy: .public)"
            )
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let request = response.notification.request
        let selection = response.actionIdentifier
        Task { @MainActor in
            defer { completionHandler() }
            if selection == UNNotificationDefaultActionIdentifier, request.identifier.hasPrefix(ResourceNotice.prefix),
                let raw = request.content.userInfo["section"] as? String,
                let section = SectionID(rawValue: raw), section == .web || section == .ssh
            {
                self.revealResource?(section)
                return
            }
            if selection == UNNotificationDefaultActionIdentifier, let id = TaskAlert.taskID(request.identifier) {
                self.revealTask?(id)
                return
            }
            guard let action = AlertAction(rawValue: selection) else { return }
            if request.identifier == TaskAlert.previewID {
                center.removeDeliveredNotifications(withIdentifiers: [TaskAlert.previewID])
                if action == .snooze {
                    do { try await center.add(TaskAlert.snoozedPreview()) } catch {
                        self.logger.error("Preview snooze failed")
                        return
                    }
                } else {
                    center.removePendingNotificationRequests(withIdentifiers: [TaskAlert.previewID])
                }
                self.logger.notice("Preview action \(selection, privacy: .public)")
                return
            }
            guard self.applyAction?(action, request) == true else { return }
            await self.worker?.value
            self.logger.notice("Reminder action \(selection, privacy: .public)")
        }
    }
}

struct AlertAccess: View {
    @ObservedObject var alerts: TaskAlerts
    let tint: Color
    var body: some View {
        Button {
            alerts.manage()
        } label: {
            HStack(spacing: 4) {
                switch alerts.state {
                case .ready: Image(systemName: "bell.fill").foregroundStyle(tint)
                case .unknown: Label(tr("Включить"), systemImage: "bell").foregroundStyle(tint)
                case .blocked: Label(tr("Разрешить"), systemImage: "bell.slash").foregroundStyle(.orange)
                case .failed: Label(tr("Повторить"), systemImage: "exclamationmark.bell").foregroundStyle(.orange)
                }
            }.font(.system(size: 12, weight: .medium)).padding(.horizontal, 5).frame(minHeight: 20)
        }.help(tr("Уведомления о задачах")).accessibilityLabel(tr("Уведомления о задачах"))
    }
}

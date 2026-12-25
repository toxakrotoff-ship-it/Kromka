import Foundation
import UserNotifications

extension Tests {
    static func testLocalization() throws {
        precondition(AppLanguage.system.resolved(preferred: ["fr", "ru-KZ", "en"]) == .ru)
        precondition(AppLanguage.system.resolved(preferred: ["en-US", "ru"]) == .en)
        precondition(AppLanguage.system.resolved(preferred: ["fr"]) == .en)
        precondition(AppLanguage.ru.resolved(preferred: ["en"]) == .ru)

        let strings = Localization.shared
        strings.select(.ru)
        defer { strings.select(.ru) }
        let task = Todo(title: "Созвон", due: .timed(Date().addingTimeInterval(7200)), reminder: .before(30))
        let original = TaskAlert(task)!
        let request = original.request()
        let stored = try JSONEncoder().encode(task)
        let repo = RepoState(branch: "main", changes: 21, ahead: 2)
        let pods = #"{"SPBluetoothDataType":[{"device_connected":[{"Pods":{"battery_case":"42%"}}]}]}"#
        let device = Accessory.parse(Data(pods.utf8))[0]
        precondition(device.parts == ["Кейс 42%"] && repo.changesLabel == "21 изменение")
        precondition(AlertAction.category.actions.first?.title == "Готово")
        strings.select(.en)
        precondition(SectionID.tasks.label == "Tasks" && tr(StyleTab.panel.rawValue) == "Panel")
        precondition(tr("Осталось %@%%", "12.5") == "12.5% left")
        precondition(tr("Ветка %@", "release/100%") == "Branch release/100%")
        precondition(tr("missing") == "missing")
        precondition(Importance.high.rawValue == "Высокий" && tr(Importance.high.rawValue) == "High")
        precondition(device.parts == ["Case 42%"] && repo.changesLabel == "21 changes")
        precondition(RepoState(branch: "main", changes: 1).changesLabel == "1 change")
        precondition(repo.syncLabel == "Commits  ·  2 ahead")
        let notice = ResourceNotice(ids: ["ssh:demo"], reasons: ["ssh:demo": "порт недоступен"])
        precondition(notice.request().content.body == "Two failed checks · port unreachable")
        precondition(Reminder.intervalLabel(95) == "1 h 35 min before")
        precondition(AlertAction.category.actions.map(\.title) == ["Done", "In 10 minutes"])
        let decoded = try JSONDecoder().decode(Todo.self, from: stored)
        let translated = TaskAlert(decoded)!
        precondition(decoded == task && translated.title == "Созвон" && translated.fire == original.fire)
        precondition(translated.owns(request) && !translated.matches(request))
        precondition(translated.body.contains("30 min before") && translated.body.hasPrefix("Due "))
        let start = utc.startOfDay(for: midnight)
        let parsed = QuickTask.parse(tr("Созвон завтра в 15:00 за 30 минут #Demo"), now: start, calendar: utc)!
        precondition(parsed.title == "Call" && parsed.details.tag == "Demo" && parsed.reminder == .before(30))
        precondition(parsed.due?.label(at: start, calendar: utc) == "Tomorrow  15:00")
        precondition(
            QuickTask.parse("Позвонить через 2 ч", now: start, calendar: utc)?.due
                == .timed(start.addingTimeInterval(7200)))
        strings.select(.ru)
        let next = QuickTask.parse("Call in 2 hours urgent", now: start, calendar: utc)!
        precondition(
            next.title == "Call" && next.due == .timed(start.addingTimeInterval(7200))
                && next.details.importance == .high)
        let repeating = QuickTask.parse(
            "Sync every week the day after tomorrow at 10:30 1 hour before", now: start, calendar: utc)!
        precondition(
            repeating.title == "Sync" && repeating.details.cycle == .weekly && repeating.reminder == .before(60))
        precondition(repeating.due == .timed(start.addingTimeInterval(210600)))
        precondition(SectionID.tasks.label == "Задачи" && device.parts == ["Кейс 42%"])
        print("PASS RU/EN switching, cached data, alerts, preferences and bilingual quick entry")
    }
}

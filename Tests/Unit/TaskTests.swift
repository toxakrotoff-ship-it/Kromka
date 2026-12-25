import Foundation
import UserNotifications

extension Tests {
    static func testReminders() throws {
        let oldShelf =
            #"{"apps":["App"],"folders":["Folder"],"tasks":[{"id":"27B412A1-3C41-400A-99D4-B623E0434843","title":"Старая задача","done":false}]}"#
        var list = try JSONDecoder().decode(Shelf.self, from: Data(oldShelf.utf8))
        precondition(list.tasks.count == 1 && list.tasks[0].due == nil)
        let day = Deadline(midnight, timed: false, calendar: utc)
        let noon = Deadline(midnight.addingTimeInterval(43200), timed: true, calendar: utc)
        precondition(!day.hasTime && noon.hasTime)
        precondition(!day.late(at: Date(timeIntervalSince1970: 86399), calendar: utc))
        precondition(day.late(at: Date(timeIntervalSince1970: 86400), calendar: utc))
        precondition(!noon.late(at: Date(timeIntervalSince1970: 43199), calendar: utc))
        precondition(noon.late(at: Date(timeIntervalSince1970: 43200), calendar: utc))
        precondition(noon.label(at: midnight, calendar: utc) == "Сегодня  12:00")
        precondition(day.label(at: midnight.addingTimeInterval(-86400), calendar: utc) == "Завтра")
        precondition(day.label(at: midnight.addingTimeInterval(86400), calendar: utc) == "Вчера")
        list.tasks[0].due = day
        list.addTask("Новая", due: noon)
        let savedList = try JSONDecoder().decode(Shelf.self, from: JSONEncoder().encode(list))
        precondition(savedList == list)
        list.tasks[0].due = nil
        precondition(list.tasks[0].title == "Новая" && list.tasks[1].due == day)
        print("PASS old shelf, deadlines, midnight and minute boundary")
        let oldTask =
            #"{"id":"27B412A1-3C41-400A-99D4-B623E0434843","title":"Демо","done":false,"due":{"timed":{"_0":12345678}}}"#
        let oldTimed = try JSONDecoder().decode(Todo.self, from: Data(oldTask.utf8))
        precondition(oldTimed.reminder == nil && TaskAlert(oldTimed, calendar: utc)?.fire == oldTimed.due?.date())
        let tenPast = Deadline.timed(Date(timeIntervalSince1970: 87000))
        var sample = Todo(title: "Проверить", due: tenPast, reminder: .before(25))
        let first = TaskAlert(sample, calendar: utc)!
        precondition(first.fire == Date(timeIntervalSince1970: 85500))
        precondition(TaskAlert.upcoming([sample], now: first.fire).isEmpty)
        for lead in [0, 5, 15, 60, 120, 1440, 2925] {
            sample.reminder = .before(lead)
            let changed = TaskAlert(sample, calendar: utc)!
            precondition(
                changed.id == first.id && changed.fire == tenPast.date().addingTimeInterval(-Double(lead * 60)))
        }
        sample.reminder = .off
        precondition(TaskAlert(sample) == nil)
        sample.reminder = nil
        sample.due = day
        precondition(TaskAlert(sample, calendar: utc)!.fire == Date(timeIntervalSince1970: 32400))
        sample.reminder = .at(750)
        precondition(TaskAlert(sample, calendar: utc)!.fire == Date(timeIntervalSince1970: 45000))
        sample.done = true
        precondition(TaskAlert(sample) == nil)
        sample.done = false
        sample.due = nil
        precondition(TaskAlert(sample) == nil)
        let tomorrow = Date().addingTimeInterval(86400)
        sample.due = Deadline(tomorrow, timed: true)
        sample.reminder = .before(15)
        let future = TaskAlert(sample)!
        let request = future.request()
        let preview = TaskAlert.previewRequest()
        precondition(preview.trigger == nil && !preview.identifier.hasPrefix(TaskAlert.prefix))
        precondition(preview.content.body.contains("за 5 мин") && preview.content.sound != nil)
        precondition(future.matches(request))
        let actions = AlertAction.category.actions
        precondition(actions.map(\.identifier) == [AlertAction.complete.rawValue, AlertAction.snooze.rawValue])
        precondition(actions.allSatisfy { !$0.options.contains(.foreground) })
        precondition(request.content.categoryIdentifier == AlertAction.category.identifier)
        precondition(preview.content.categoryIdentifier == request.content.categoryIdentifier)
        let testRepeat = TaskAlert.snoozedPreview()
        precondition((testRepeat.trigger as? UNTimeIntervalNotificationTrigger)?.timeInterval == 600)
        precondition(testRepeat.identifier == preview.identifier && testRepeat.trigger?.repeats == false)
        let legacy = request.content.mutableCopy() as! UNMutableNotificationContent
        legacy.categoryIdentifier = ""
        precondition(
            !future.matches(UNNotificationRequest(identifier: future.id, content: legacy, trigger: request.trigger)))
        var demo = Shelf(apps: [], folders: [], tasks: [oldTimed, sample])
        precondition(!demo.apply(.complete, to: preview))
        precondition(!demo.apply(.snooze, to: testRepeat))
        let click = future.fire.addingTimeInterval(8)
        precondition(demo.apply(.snooze, to: request, now: click))
        precondition(demo.tasks[0] == oldTimed && !demo.tasks[1].done)
        precondition(demo.tasks[1].due == sample.due && demo.tasks[1].reminder == sample.reminder)
        precondition(!demo.apply(.complete, to: request))
        precondition(!demo.apply(.snooze, to: request))
        let demoSaved = try JSONEncoder().encode(demo)
        demo = try JSONDecoder().decode(Shelf.self, from: demoSaved)
        let repeatAlert = TaskAlert(demo.tasks[1])!
        precondition(repeatAlert.fire == click.addingTimeInterval(600) && repeatAlert.id == future.id)
        precondition(TaskAlert.upcoming(demo.tasks, now: click) == [repeatAlert])
        precondition(repeatAlert.matches(repeatAlert.request()))
        var edited = demo
        edited.tasks[1].due = .timed(tomorrow.addingTimeInterval(3600))
        precondition(edited.tasks[1].snoozedUntil == nil && !edited.apply(.complete, to: repeatAlert.request()))
        edited = demo
        edited.tasks[1].reminder = .off
        precondition(edited.tasks[1].snoozedUntil == nil && TaskAlert(edited.tasks[1]) == nil)
        precondition(demo.apply(.snooze, to: repeatAlert.request(), now: repeatAlert.fire))
        let second = TaskAlert(demo.tasks[1])!
        precondition(second.fire == repeatAlert.fire.addingTimeInterval(600))
        precondition(demo.apply(.complete, to: second.request()))
        precondition(demo.tasks[1].done && demo.tasks[1].snoozedUntil == nil && demo.tasks[0] == oldTimed)
        precondition(TaskAlert.upcoming(demo.tasks, now: click).isEmpty)
        precondition(!demo.apply(.snooze, to: second.request()))
        demo.tasks[1].done = false
        precondition(!demo.apply(.complete, to: second.request()))
        demo.tasks[1].due = day
        demo.tasks[1].reminder = .at(545)
        let dayRequest = TaskAlert(demo.tasks[1])!.request()
        precondition(demo.apply(.snooze, to: dayRequest, now: click))
        precondition(demo.tasks[1].due == day && TaskAlert(demo.tasks[1])?.localDay == false)
        print(
            "PASS native actions, upgrade, repeat +600s, restart, completion, all-day, stale actions and isolated test banner"
        )
        sample.reminder = .before(60)
        let moved = TaskAlert(sample)!
        precondition(moved.id == future.id && !moved.matches(request))
        sample.due = Deadline(tomorrow, timed: false)
        sample.reminder = .at(545)
        let morning = TaskAlert(sample)!
        precondition(morning.matches(morning.request()))
        let decodedSample = try JSONDecoder().decode(Todo.self, from: JSONEncoder().encode(sample))
        precondition(decodedSample == sample)
        print(
            "PASS old tasks, exact, early, cross-midnight, all-day, off, complete, remove, native triggers, replace and persistence"
        )
    }

    static func testQuickTask() throws {
        let start = Date(timeIntervalSince1970: 12 * 3600)
        let parsed = QuickTask.parse("Собрать проект завтра в 15:00 за 30 минут #Demo", now: start, calendar: utc)!
        precondition(parsed.title == "Собрать проект" && parsed.details.tag == "Demo")
        precondition(parsed.due?.date() == Date(timeIntervalSince1970: 39 * 3600) && parsed.reminder == .before(30))
        let raw = QuickTask.parse("Созвон 28.12.2026 в 07:25 за 2 часа срочно #разработка", now: start, calendar: utc)!
        precondition(raw.title == "Созвон" && raw.details.importance == .high && raw.details.tag == "разработка")
        precondition(raw.reminder == .before(120))
        precondition(
            QuickTask.parse("Счета через 25 мин", now: start, calendar: utc)?.due?.date()
                == start.addingTimeInterval(1500))
        var repeatItem = QuickTask.parse("Статус по будням завтра в 10:00", now: start, calendar: utc)!
        let weekend = QuickTask.parse("Статус по будням послезавтра в 10:00", now: start, calendar: utc)!
        precondition(utc.component(.weekday, from: weekend.due!.date()) == 2)
        repeatItem.details.steps = [Subtask(title: "Демо", done: true)]
        repeatItem.complete(now: start, calendar: utc)
        precondition(
            !repeatItem.done && repeatItem.details.steps[0].done == false
                && utc.component(.weekday, from: repeatItem.due!.date()) == 2)
        let encoded = try JSONEncoder().encode(repeatItem)
        let restoredItem = try JSONDecoder().decode(Todo.self, from: encoded)
        precondition(restoredItem == repeatItem)
        var work = Shelf(apps: [], folders: [], tasks: [parsed, raw, repeatItem])
        work.moveTask(repeatItem.id, to: parsed.id)
        precondition(work.tasks == [repeatItem, parsed, raw])
        print("PASS natural input, recurrence, subtasks, ordering")
    }

    static func testShelf() throws {
        var shelf = Shelf.initial()
        print("Detected", shelf.apps.count, "apps and", shelf.folders.count, "folders")
        shelf.addTask("  ")
        shelf.addTask("  Демо  ")
        precondition(shelf.tasks.count == 1 && shelf.tasks.first?.title == "Демо")
        shelf.tasks[0].done = true
        let restored = try JSONDecoder().decode(Shelf.self, from: JSONEncoder().encode(shelf))
        precondition(restored == shelf)
        print("PASS tasks and persistence")
    }
}

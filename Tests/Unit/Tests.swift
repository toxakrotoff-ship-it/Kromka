import Foundation
import CoreGraphics
import UserNotifications

@main struct Tests {
    static func testOutages() {
        var watch = OutageTracker()
        let web = "web:example.com", ssh = "ssh:test", pwa = "web:" + "pwa:example.com/app/"
        let base = Date(timeIntervalSince1970:400)
        func sample(_ id:String,_ second:Double,_ reason:String?) -> ResourceCheck {
            ResourceCheck(id:id,checked:base.addingTimeInterval(second),problem:reason)
        }
        func check(_ id:String,_ second:Double,_ reason:String?) {
            watch.observe(sample(id,second,reason),now:base.addingTimeInterval(second))
        }
        check(web,0,"HTTP 500")
        watch.observe(sample(web,0,"HTTP 500"),now:base.addingTimeInterval(22))
        precondition(watch.notices.isEmpty && watch.pending[web] == base.addingTimeInterval(20))
        check(web,19,"HTTP 500")
        precondition(watch.notices.isEmpty)
        check(web,20,nil)
        precondition(watch.notices.isEmpty && watch.pending.isEmpty)
        for id in [web,ssh,pwa] { check(id,30,"нет ответа"); check(id,50,"нет ответа") }
        precondition(watch.notices.count == 1)
        let group = watch.notices[0]
        let banner = group.request()
        precondition(group.down && group.section == .web && group.ids.count == 3)
        precondition(banner.content.body.contains("PWA · example.com/app/") && banner.content.body.contains("SSH · test"))
        precondition(banner.content.sound != nil && banner.trigger == nil && TaskAlert.taskID(banner.identifier) == nil)
        precondition(banner.content.categoryIdentifier.isEmpty && banner.content.userInfo["section"] as? String == "web")
        watch.accepted(group)
        for id in [web,ssh,pwa] { check(id,350,"нет ответа") }
        precondition(watch.notices.isEmpty)
        let stored = watch.announced
        watch = OutageTracker()
        watch.announced = stored
        check(ssh,360,"нет ответа")
        precondition(watch.notices.isEmpty)
        check(ssh,380,nil)
        let restored = watch.notices[0]
        precondition(!restored.down && restored.section == .ssh && restored.request().content.sound == nil)
        watch.accepted(restored)
        check(ssh,381,nil)
        precondition(watch.notices.isEmpty)
        check(ssh,401,"порт недоступен")
        watch.discardSamples()
        check(ssh,430,"порт недоступен")
        precondition(watch.notices.isEmpty)
        check(ssh,450,"порт недоступен")
        precondition(watch.notices.first?.request().content.body.contains("порт недоступен") == true)
        watch.keep([web])
        precondition(watch.announced == [web] && watch.notices.isEmpty)
        check(web,500,nil)
        precondition(watch.notices.count == 1 && !watch.notices[0].down)
        let brokenPWA = SiteStatus(status:200,ms:101,expiry:nil,issue:"Сбой JS")
        precondition(ResourceCheck.web("pwa:example.com/app/",brokenPWA).problem == "Сбой JS")
        precondition(ResourceCheck.web("example.com",SiteStatus(status:503,ms:10,expiry:nil)).problem == "HTTP 503")
        precondition(ResourceCheck.web("example.com",SiteStatus(status:302,ms:11,expiry:nil)).problem == nil)
        precondition(ResourceCheck.ssh("x",SSHHealth(reachable:false,ms:10)).problem != nil)
        print("PASS availability: cache, retry, grouping, muted recovery, no repeats after restart, network reset, disabled targets, PWA, HTTP, SSH, notification routing")
    }
    static func main() throws {
        testOutages()
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        let midnight = Date(timeIntervalSince1970: 7)
        let oldClock = #"{"face":"DOT","size":36,"twelve":true,"seconds":true,"dateLook":"Краткая","side":"Слева","ink":"Небо"}"#
        var migrated = try JSONDecoder().decode(ClockStyle.self, from: Data(oldClock.utf8))
        precondition(migrated.face == .dot && migrated.dateStyle == DateOptions() && migrated.dateLook == .short)
        migrated.dateStyle.face = .calendar
        migrated.resetClock()
        precondition(migrated.face == .rounded && migrated.dateStyle.face == .calendar && migrated.side == .left)
        migrated.face = .outline
        migrated.resetDate()
        precondition(migrated.dateStyle == DateOptions() && migrated.face == .outline)
        let oldShelf = #"{"apps":["App"],"folders":["Folder"],"tasks":[{"id":"27B412A1-3C41-400A-99D4-B623E0434843","title":"Старая задача","done":false}]}"#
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
        print("PASS legacy clock, independent resets, old shelf, deadlines, midnight and minute boundary")
        let oldTask = #"{"id":"27B412A1-3C41-400A-99D4-B623E0434843","title":"Демо","done":false,"due":{"timed":{"_0":12345678}}}"#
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
            precondition(changed.id == first.id && changed.fire == tenPast.date().addingTimeInterval(-Double(lead * 60)))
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
        precondition(!future.matches(UNNotificationRequest(identifier: future.id, content: legacy, trigger: request.trigger)))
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
        print("PASS native actions, upgrade, repeat +600s, restart, completion, all-day, stale actions and isolated test banner")
        sample.reminder = .before(60)
        let moved = TaskAlert(sample)!
        precondition(moved.id == future.id && !moved.matches(request))
        sample.due = Deadline(tomorrow, timed: false)
        sample.reminder = .at(545)
        let morning = TaskAlert(sample)!
        precondition(morning.matches(morning.request()))
        let decodedSample = try JSONDecoder().decode(Todo.self, from: JSONEncoder().encode(sample))
        precondition(decodedSample == sample)
        print("PASS old tasks, exact, early, cross-midnight, all-day, off, complete, remove, native triggers, replace and persistence")
        let start = Date(timeIntervalSince1970: 12 * 3600)
        let parsed = QuickTask.parse("Собрать проект завтра в 15:00 за 30 минут #Demo", now:start,calendar:utc)!
        precondition(parsed.title == "Собрать проект" && parsed.details.tag == "Demo")
        precondition(parsed.due?.date() == Date(timeIntervalSince1970:39*3600) && parsed.reminder == .before(30))
        let raw = QuickTask.parse("Созвон 28.12.2026 в 07:25 за 2 часа срочно #разработка", now:start,calendar:utc)!
        precondition(raw.title == "Созвон" && raw.details.importance == .high && raw.details.tag == "разработка")
        precondition(raw.reminder == .before(120))
        precondition(QuickTask.parse("Счета через 25 мин",now:start,calendar:utc)?.due?.date() == start.addingTimeInterval(1500))
        var repeatItem = QuickTask.parse("Статус по будням завтра в 10:00",now:start,calendar:utc)!
        let weekend = QuickTask.parse("Статус по будням послезавтра в 10:00", now:start,calendar:utc)!
        precondition(utc.component(.weekday,from:weekend.due!.date()) == 2)
        repeatItem.details.steps = [Subtask(title:"Демо",done:true)]
        repeatItem.complete(now:start,calendar:utc)
        precondition(!repeatItem.done && repeatItem.details.steps[0].done == false && utc.component(.weekday,from:repeatItem.due!.date()) == 2)
        let encoded = try JSONEncoder().encode(repeatItem)
        let restoredItem = try JSONDecoder().decode(Todo.self,from:encoded)
        precondition(restoredItem == repeatItem)
        var work = Shelf(apps:[],folders:[],tasks:[parsed,raw,repeatItem])
        work.moveTask(repeatItem.id,to:parsed.id)
        precondition(work.tasks == [repeatItem,parsed,raw])
        var board = Board()
        precondition(Set(board.order) == Set(SectionID.allCases))
        board.move(.web,to:.git)
        board.swapPage(.git)
        board.fold(.web)
        board.sizes[.tasks] = .large
        board.auto = true
        precondition(board.page(0).contains(.git) && board.folded.contains(.web))
        precondition(board.theme(.sunset,hour:7) == .frost && board.theme(.sunset,hour:20) == .midnight)
        let savedBoard = try JSONDecoder().decode(Board.self,from:JSONEncoder().encode(board))
        precondition(savedBoard == board)
        let status = RepoState.parse("## test...origin/test [ahead 3, behind 2]\0R  b\0a\0?? c\0")
        precondition(status?.changes == 2 && status?.ahead == 3 && status?.behind == 2)
        precondition(status?.syncLabel == "Коммиты  ·  3 к отправке  ·  2 к получению")
        for (count,label) in [0:"Без изменений", 2:"2 изменения", 11:"11 изменений", 181:"181 изменение", 416:"416 изменений"] {
            let state = RepoState(branch:"main",changes:count)
            precondition(state.changesLabel == label && state.syncLabel == nil)
        }
        print("PASS project labels for changes and incoming/outgoing commits")
        precondition(!LocalTools.validAlias("-o") && !LocalTools.validAlias("test; echo") && LocalTools.validAlias("demo-web"))
        precondition(LocalTools.domain("https://Example.com/") == "example.com" && LocalTools.domain("https://a@b.com/") == nil)
        precondition(Shelf.initial().folders.isEmpty)
        precondition(SiteProbe.endpoint(" HTTPS://Example.com/ABC/ ") == "example.com/ABC/")
        precondition(SiteProbe.address("https://192.0.2.1:8443/login")?.absoluteString == "https://192.0.2.1:8443/login")
        precondition(SiteProbe.address("http://example.com/login") == nil)
        let pwa = SiteProbe.address("pwa:example.com/web/Demo")!
        precondition(pwa.absoluteString == "https://example.com/web/Demo/" && pwa.path(percentEncoded: true) == "/web/Demo/")
        precondition(SiteProbe.asset(in: #"<script src="/web/Demo/assets/main.js">"#, root: pwa)?.absoluteString == "https://example.com/web/Demo/assets/main.js")
        precondition(SiteProbe.asset(in: #"<script src="//other.com/web/Demo/assets/main.js">"#, root: pwa) == nil)
        for rejected in ["https://x:y@example.com/login", "https://192.0.2.400", "ftp://example.com/", "example.com/?token=fake","https://example.com:0/","file:///tmp/example","https://example.com/#secret"] {
            precondition(SiteProbe.endpoint(rejected) == nil)
        }
        print("PASS HTTPS paths, IP, ports, PWA script origin and rejected URLs")
        precondition(!SiteStatus(status:200,ms:120,expiry:nil,issue:"Ошибка PWA").up)
        precondition(SiteStatus(status:302,ms:120,expiry:nil).up)
        let pods = #"{"SPBluetoothDataType":[{"device_connected":[{"AirPods":{"device_batteryLevelLeft":"63%","device_batteryLevelRight":"70%","device_batteryLevelCase":"42%"}}]}]}"#
        precondition(Accessory.parse(Data(pods.utf8)).first?.parts == ["Кейс 42%", "Л 63%", "П 70%"])
        print("PASS natural input, recurrence, subtasks, ordering, board, Git, SSH aliases, HTTPS hosts, three AirPods levels")
        var look = Appearance()
        precondition(look.clock.time(midnight, calendar: utc).digits == "00:00")
        look.clock.twelve = true
        look.clock.seconds = true
        precondition(look.clock.time(midnight, calendar: utc) == ("12:00:07", "AM"))
        precondition(look.clock.time(midnight.addingTimeInterval(43200), calendar: utc) == ("12:00:07", "PM"))
        precondition(look.clock.time(midnight.addingTimeInterval(82800), calendar: utc) == ("11:00:07", "PM"))
        for section in SectionID.allCases {
            look.panel.toggle(section)
            precondition(!look.panel.shows(section))
        }
        let decoded = try JSONDecoder().decode(Appearance.self, from: JSONEncoder().encode(look))
        precondition(decoded == look)
        for face in ClockFace.allCases {
            look.clock.face = face
            let restored = try JSONDecoder().decode(Appearance.self, from: JSONEncoder().encode(look))
            precondition(restored == look)
        }
        for glyph in "0123456789:DOT" {
            let rows = DotMatrix.rows[glyph]!
            precondition(rows.count == 7 && rows.contains(where: { $0 != 0 }))
            precondition(rows.allSatisfy { Int($0) < (1 << DotMatrix.width(glyph)) })
        }
        precondition(Set("0123456789".map { DotMatrix.rows[$0]! }).count == 10)
        precondition(DotMatrix.columns("00:00") == 25 && DotMatrix.columns("12:59:59") == 39)
        precondition(DotMatrix.columns("9:05") == 19)
        print("PASS all clock faces, DOT digits, column widths and masks")
        look.clock = ClockStyle()
        precondition(look.panel.hidden.count == SectionID.allCases.count)
        print("PASS 12h, 24h, noon, midnight, clock reset, widget preferences")
        precondition(PanelLayout.thumb(content: 390, viewport: 400, offset: 0) == nil)
        let top = PanelLayout.thumb(content: 900, viewport: 400, offset: -30)!
        let end = PanelLayout.thumb(content: 900, viewport: 400, offset: 510)!
        precondition(top.minY == 0 && end.maxY == 400 && top.width <= 3)
        precondition(PanelLayout.height(screen: 650, events: 3, tasks: 15) == 630)
        precondition(PanelLayout.height(screen: 980, events: 2, tasks: 0) == 626)
        print("PASS adaptive panel, no overflow, overscroll, indicator bounds")
        precondition(PanelLayout.fitted(screen: 970, current: 630, content: 480, viewport: 460) == 660)
        precondition(PanelLayout.fitted(screen: 800, current: 640, content: 1320, viewport: 470) == 780)
        let line = #"{"payload":{"bundleIdentifier":"net.imput.helium","title":"Demo","playing":true,"timestampEpochMicros":100000000,"durationMicros":3810621000,"elapsedTimeMicros":20000000,"playbackRate":1.5}}"#
        let item = MediaInfo.decode(line)!
        let example = line.replacingOccurrences(of: #""playing":true"#, with: #""playing":true,"supportedCommands":[{"id":24,"enabled":true}]"#)
        let seekable = MediaInfo.decode(example)!
        let another = MediaInfo.decode(example.replacingOccurrences(of: "Demo", with: "Other"))!
        precondition(!seekable.agrees(with: another) && !seekable.agrees(with: item) && seekable.agrees(with: seekable))
        precondition(item.target(fraction: 0.5) == nil)
        precondition(seekable.target(fraction: 0.5) == 1905.3105)
        precondition(seekable.target(fraction: -2) == 0 && seekable.target(fraction: 1.5) == item.duration)
        precondition(seekable.target(fraction: .nan) == nil)
        let limit = Quota.parse(["rateLimitsByLimitId":["codex":["primary":["usedPercent":30.0, "windowDurationMins":10080], "secondary":["usedPercent":88.0,"windowDurationMins":300]]]])
        precondition(limit.count == 2 && limit[0].remaining == 70 && limit[1].remaining == 12)
        precondition(Quota.parse(["rateLimits":["primary":["usedPercent":NSNull()]]]).isEmpty)
        let savedFX = try JSONDecoder().decode(Effects.self, from: JSONEncoder().encode(Effects()))
        precondition(savedFX == Effects())
        print("PASS seek support, target, bounds, two quota windows, no invented values, effects")
        let now = Date(timeIntervalSince1970: 110)
        precondition(item.elapsed(at: now) == 35)
        precondition(item.elapsed(at: Date(timeIntervalSince1970: 9999)) == item.duration)
        precondition(MediaInfo.clock(item.duration!) == "1:03:30")
        let paused = MediaInfo.decode(line.replacingOccurrences(of: "true", with: "false"))!
        precondition(paused.elapsed(at: now) == 20)
        let seek = MediaInfo.decode(line.replacingOccurrences(of: "20000000", with: "3000000"))!
        precondition(seek.elapsed(at: now) == 18)
        let live = MediaInfo.decode(line.replacingOccurrences(of: "3810621000", with: "0"))!
        precondition(live.duration == nil && live.elapsed(at: now) == 35)
        precondition(MediaInfo.decode(#"{"payload":null}"#) == nil)
        print("PASS 20pt overflow, screen cap, 1.5x, pause, seek, hours, live, clear")
        var state = EdgeTrigger()
        let screen = CGRect(x: -1440, y: 100, width: 1440, height: 900)
        let p = CGPoint(x: -1440, y: 550)
        let other = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let frame = CGRect(x: -1430, y: 250, width: 320, height: 600)
        precondition(!EdgeTrigger.inZone(.init(x: -1436, y: 550), screen: screen))
        precondition(!EdgeTrigger.inZone(.init(x: -1440, y: 661), screen: screen))
        precondition(!state.opens(p, on: screen, now: 0))
        precondition(!state.opens(p, on: screen, now: 0.13))
        precondition(!state.opens(.zero, on: other, now: 0.15))
        precondition(!state.opens(p, on: screen, now: 0.2))
        precondition(state.opens(p, on: screen, now: 0.4))
        precondition(!state.closes(p, panel: frame, busy: false, now: 1))
        precondition(!state.closes(.zero, panel: frame, busy: false, now: 2))
        precondition(!state.closes(.zero, panel: frame, busy: true, now: 3))
        precondition(!state.closes(.zero, panel: frame, busy: false, now: 4))
        precondition(state.closes(.zero, panel: frame, busy: false, now: 4.5))
        state.dismissed()
        precondition(!state.opens(p, on: screen, now: 5))
        precondition(!state.opens(p, on: screen, now: 6))
        precondition(!state.opens(.zero, on: nil, now: 7))
        precondition(!state.opens(p, on: screen, now: 8))
        precondition(state.opens(p, on: screen, now: 8.2))
        var shelf = Shelf.initial()
        print("Detected", shelf.apps.count, "apps and", shelf.folders.count, "folders")
        shelf.addTask("  ")
        shelf.addTask("  Демо  ")
        precondition(shelf.tasks.count == 1 && shelf.tasks.first?.title == "Демо")
        shelf.tasks[0].done = true
        let restored = try JSONDecoder().decode(Shelf.self, from: JSONEncoder().encode(shelf))
        precondition(restored == shelf)
        print("PASS edge, dwell, gap, close, hold, rearm, tasks, persistence")
        var history = UsageHistory()
        for t in 0...120 { history.append(time: Double(t), cpu: 115, ram: 14) }
        precondition(history.readings.count == 31 && history.readings.first?.time == 60)
        precondition(history.readings.last?.cpu == 100)
        history.append(time: 200, cpu: 12, ram: 10)
        precondition(history.readings.count == 1)
        print("PASS sliding minute, sample rate, bounds, sleep gap")
    }
}

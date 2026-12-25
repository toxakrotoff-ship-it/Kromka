import Foundation
import UserNotifications

extension Tests {
    static func testOutages() {
        var watch = OutageTracker()
        let web = "web:example.com"
        let ssh = "ssh:test"
        let pwa = "web:" + "pwa:example.com/app/"
        let base = Date(timeIntervalSince1970: 400)
        func sample(_ id: String, _ second: Double, _ reason: String?) -> ResourceCheck {
            ResourceCheck(id: id, checked: base.addingTimeInterval(second), problem: reason)
        }
        func check(_ id: String, _ second: Double, _ reason: String?) {
            watch.observe(sample(id, second, reason), now: base.addingTimeInterval(second))
        }
        check(web, 0, "HTTP 500")
        watch.observe(sample(web, 0, "HTTP 500"), now: base.addingTimeInterval(22))
        precondition(watch.notices.isEmpty && watch.pending[web] == base.addingTimeInterval(20))
        check(web, 19, "HTTP 500")
        precondition(watch.notices.isEmpty)
        check(web, 20, nil)
        precondition(watch.notices.isEmpty && watch.pending.isEmpty)
        for id in [web, ssh, pwa] {
            check(id, 30, "нет ответа")
            check(id, 50, "нет ответа")
        }
        precondition(watch.notices.count == 1)
        let group = watch.notices[0]
        let banner = group.request()
        precondition(group.down && group.section == .web && group.ids.count == 3)
        precondition(
            banner.content.body.contains("PWA · example.com/app/") && banner.content.body.contains("SSH · test"))
        precondition(banner.content.sound != nil && banner.trigger == nil && TaskAlert.taskID(banner.identifier) == nil)
        precondition(
            banner.content.categoryIdentifier.isEmpty && banner.content.userInfo["section"] as? String == "web")
        watch.accepted(group)
        for id in [web, ssh, pwa] { check(id, 350, "нет ответа") }
        precondition(watch.notices.isEmpty)
        let stored = watch.announced
        watch = OutageTracker()
        watch.announced = stored
        check(ssh, 360, "нет ответа")
        precondition(watch.notices.isEmpty)
        check(ssh, 380, nil)
        let restored = watch.notices[0]
        precondition(!restored.down && restored.section == .ssh && restored.request().content.sound == nil)
        watch.accepted(restored)
        check(ssh, 381, nil)
        precondition(watch.notices.isEmpty)
        check(ssh, 401, "порт недоступен")
        watch.discardSamples()
        check(ssh, 430, "порт недоступен")
        precondition(watch.notices.isEmpty)
        check(ssh, 450, "порт недоступен")
        precondition(watch.notices.first?.request().content.body.contains("порт недоступен") == true)
        watch.keep([web])
        precondition(watch.announced == [web] && watch.notices.isEmpty)
        check(web, 500, nil)
        precondition(watch.notices.count == 1 && !watch.notices[0].down)
        let brokenPWA = SiteStatus(status: 200, ms: 101, expiry: nil, issue: "Сбой JS")
        precondition(ResourceCheck.web("pwa:example.com/app/", brokenPWA).problem == "Сбой JS")
        precondition(
            ResourceCheck.web("example.com", SiteStatus(status: 503, ms: 10, expiry: nil)).problem == "HTTP 503")
        precondition(ResourceCheck.web("example.com", SiteStatus(status: 302, ms: 11, expiry: nil)).problem == nil)
        precondition(ResourceCheck.ssh("x", SSHHealth(reachable: false, ms: 10)).problem != nil)
        print(
            "PASS availability: cache, retry, grouping, muted recovery, no repeats after restart, network reset, disabled targets, PWA, HTTP, SSH, notification routing"
        )
    }

    static func testLocalTools() {
        let status = RepoState.parse("## test...origin/test [ahead 3, behind 2]\0R  b\0a\0?? c\0")
        precondition(status?.changes == 2 && status?.ahead == 3 && status?.behind == 2)
        precondition(status?.syncLabel == "Коммиты  ·  3 к отправке  ·  2 к получению")
        for (count, label) in [
            0: "Без изменений", 2: "2 изменения", 11: "11 изменений", 181: "181 изменение", 416: "416 изменений",
        ] {
            let state = RepoState(branch: "main", changes: count)
            precondition(state.changesLabel == label && state.syncLabel == nil)
        }
        print("PASS project labels for changes and incoming/outgoing commits")
        precondition(
            !LocalTools.validAlias("-o") && !LocalTools.validAlias("test; echo") && LocalTools.validAlias("demo-web"))
        precondition(
            LocalTools.domain("https://Example.com/") == "example.com" && LocalTools.domain("https://a@b.com/") == nil)
        precondition(Shelf.initial().folders.isEmpty)
        precondition(SiteProbe.endpoint(" HTTPS://Example.com/ABC/ ") == "example.com/ABC/")
        precondition(
            SiteProbe.address("https://192.0.2.1:8443/login")?.absoluteString == "https://192.0.2.1:8443/login")
        precondition(SiteProbe.address("http://example.com/login") == nil)
        let pwa = SiteProbe.address("pwa:example.com/web/Demo")!
        precondition(
            pwa.absoluteString == "https://example.com/web/Demo/" && pwa.path(percentEncoded: true) == "/web/Demo/")
        precondition(
            SiteProbe.asset(in: #"<script src="/web/Demo/assets/main.js">"#, root: pwa)?.absoluteString
                == "https://example.com/web/Demo/assets/main.js")
        precondition(SiteProbe.asset(in: #"<script src="//other.com/web/Demo/assets/main.js">"#, root: pwa) == nil)
        for rejected in [
            "https://x:y@example.com/login", "https://192.0.2.400", "ftp://example.com/", "example.com/?token=fake",
            "https://example.com:0/", "file:///tmp/example", "https://example.com/#secret",
        ] {
            precondition(SiteProbe.endpoint(rejected) == nil)
        }
        print("PASS HTTPS paths, IP, ports, PWA script origin and rejected URLs")
        precondition(!SiteStatus(status: 200, ms: 120, expiry: nil, issue: "Ошибка PWA").up)
        precondition(SiteStatus(status: 302, ms: 120, expiry: nil).up)
        let pods =
            #"{"SPBluetoothDataType":[{"device_connected":[{"AirPods":{"device_batteryLevelLeft":"63%","device_batteryLevelRight":"70%","device_batteryLevelCase":"42%"}}]}]}"#
        let headset = Accessory.parse(Data(pods.utf8)).first
        precondition(headset?.parts == ["Кейс 42%", "Л 63%", "П 70%"])
        precondition(headset?.primaryCharge == 42)
        let mouse = #"{"SPBluetoothDataType":[{"device_connected":[{"Mouse":{"battery":"101%"}}]}]}"#
        let devices = Accessory.parse(Data(mouse.utf8))
        precondition(devices.count == 1 && devices[0].primaryCharge == nil)
        print("PASS SSH aliases, HTTPS hosts, three AirPods levels")
    }

    static func testUsageHistory() {
        var history = UsageHistory()
        for t in 0...120 { history.append(time: Double(t), cpu: 115, ram: 14) }
        precondition(history.readings.count == 31 && history.readings.first?.time == 60)
        precondition(history.readings.last?.cpu == 100)
        history.append(time: 200, cpu: 12, ram: 10)
        precondition(history.readings.count == 1)
        print("PASS sliding minute, sample rate, bounds, sleep gap")
    }
}

import AppKit

final class TestDefaults: UserDefaults {
    private var values: [String: Any] = [:]
    override func set(_ value: Any?, forKey key: String) { values[key] = value }
    override func data(forKey key: String) -> Data? { values[key] as? Data }
    override func string(forKey key: String) -> String? { values[key] as? String }
}

extension App {
    func runChecks() {
        if ProcessInfo.processInfo.environment["QA_POCKET_LATENCY"] == "1" {
            measurePocketDrop()
            return
        }
        verifyPocketEdge()
        if ProcessInfo.processInfo.environment["QA_EDGE_ONLY"] == "1" {
            verifyWorkspaceViews()
            return
        }
        verifyGuideMenu()
        model.language = .ru
        let selection = statusMenu().item(withTitle: "Язык")!.submenu!
        selection.performActionForItem(at: selection.indexOfItem(withTitle: "English"))
        precondition(model.language == .en && AppLanguage.load(model.defaults) == .en)
        precondition(statusMenu().item(withTitle: "Language")?.submenu?.item(withTitle: "English")?.state == .on)
        print("PASS language menu selection, persistence and checked state")
        verifySSHLayout()
        verifyProjectSites()
        verifyResourceBanners()
        precondition(Playback.isPlayback("Video Wake Lock") && Playback.isPlayback("Playing audio"))
        precondition(!Playback.isPlayback("PreventUserIdleSystemSleep"))
        precondition(Playback.matches("net.imput.helium.helper", "net.imput.helium"))
        precondition(!Playback.matches("net.imput.helium-other", "net.imput.helium"))
        precondition(!model.clips.enabled)
        model.clips.enabled = true
        model.shelf.folders = ["Demo", "Sandbox", "Docs", "Design", "Library", "Projects"].map { "/tmp/" + $0 }
        sampleAndShowPanel(remaining: Int(ProcessInfo.processInfo.environment["QA_SAMPLES"] ?? "2") ?? 2)
    }

    private func verifyGuideMenu() {
        let original = openGuideURL
        defer { openGuideURL = original }
        let system = AppLanguage.system.resolved()
        for choice in [AppLanguage.ru, .en, .system] {
            model.language = choice
            let language = choice == .system ? system : choice
            let title = language == .ru ? "Руководство" : "User Guide"
            let menu = statusMenu()
            let index = menu.indexOfItem(withTitle: title)
            precondition(index >= 0)
            var opened: URL?
            openGuideURL = { opened = $0 }
            menu.performActionForItem(at: index)
            let expected = "https://toxakrotoff-ship-it.github.io/Kromka/guide/\(language.rawValue)/"
            precondition(opened?.absoluteString == expected)
        }
        print("PASS user guide menu title and URL in Russian, English and system mode")
    }

    private func verifySSHLayout() {
        for count in 0...24 {
            let keys = (0..<count).map { "profile-\($0)" }
            for size in WidgetSize.allCases {
                let rows = ToolWidget.sshRows(keys, size: size)
                precondition(rows.flatMap { $0 } == keys)
                precondition(rows.allSatisfy { (1...size.pick(3, 2, 1)).contains($0.count) })
                if count == 8 && size == .medium { precondition(rows.map(\.count) == [2, 2, 2, 2]) }
                if size == .small && count > 1 { precondition(rows.last!.count >= 2) }
            }
        }
        print("PASS SSH layout, all favorites in order across S/M/L, zero to 24 profiles")
    }

    private func verifyProjectSites() {
        let data = TestDefaults(suiteName: "Kromka.QA.projects." + UUID().uuidString)!
        let store = ToolStore(defaults: data)
        precondition(tr("Добавить проект") == "Add project" && tr("Добавить сайт") == "Add site")
        precondition(store.endpoints.addSite("https://Example.org/", project: "Demo") == "example.org")
        precondition(store.endpoints.addSite("example.org", project: "Other") == nil)
        precondition(store.endpoints.addSite("http://example.net", project: "Demo") == nil)
        precondition(store.endpoints.addSite("example.net/status", project: nil) == "example.net/status")
        let restored = ToolStore(defaults: data)
        precondition(restored.endpoints.hosts == ["example.org", "example.net/status"])
        precondition(restored.endpoints.links == ["Demo": "example.org"])
        restored.migrateLinks(folders: ["/a/Demo", "/b/Demo"])
        precondition(restored.endpoints.links["Demo"] == "example.org")
        restored.migrateLinks(folders: ["/a/Demo"])
        precondition(restored.endpoints.links == ["/a/Demo": "example.org"])
        print("PASS project site linking, validation, duplicates, persistence and English labels")
    }

    private func verifyResourceBanners() {
        let data = TestDefaults(suiteName: "Kromka.QA.alerts." + UUID().uuidString)!
        let store = ToolStore(defaults: data)
        precondition(
            store.endpoints.hosts.isEmpty && store.endpoints.favorites.isEmpty && store.endpoints.links.isEmpty)
        store.aliases = ["test"]
        store.endpoints.favorites = ["missing", "test"]
        precondition(store.favoriteAliases == ["test"])
        precondition(store.endpoints.resourceIDs == ["ssh:missing", "ssh:test"])
        store.endpoints.hosts = []
        let start = Date()
        func simulate(_ seconds: Double, up: Bool) {
            let now = start.addingTimeInterval(seconds)
            store.servers["test"] = SSHHealth(reachable: up, ms: 12, checked: now)
            store.monitor.tick(store, web: true, ssh: true, now: now)
        }
        simulate(0, up: false)
        precondition(store.monitor.captured.isEmpty)
        simulate(21, up: false)
        simulate(300, up: false)
        precondition(store.monitor.captured.count == 1 && store.monitor.captured[0].content.sound != nil)
        simulate(600, up: true)
        precondition(store.monitor.captured.count == 2 && store.monitor.captured[1].content.sound == nil)
        store.notifySSH = false
        simulate(650, up: false)
        simulate(675, up: false)
        precondition(store.monitor.captured.count == 2)
        precondition(store.history.events.count == 3 && store.history.events[1].since == start.addingTimeInterval(21))
        precondition(store.monitor.confirmed("ssh:test"))
        store.endpoints.favorites = []
        precondition(store.history.events.isEmpty)
        print("PASS resource monitoring through ToolStore, notification payloads and mute")
    }

    func finishChecks(saved: Shelf) {
        model.appearance = Appearance()
        precondition(model.shelf == saved)
        print("PASS click clock, settings, style persistence, hidden player stopped, all hidden, reset kept shelf")
        dismiss()
        precondition(!panel.isVisible && !model.stream.running && model.media == nil)
        print("PASS local task storage, dismiss")
        checkTextRecognition()
        verifyBeacon()
        verifyWorkspaceViews()
    }

    private func verifyBeacon() {
        let data = TestDefaults(suiteName: "Kromka.QA.edge." + UUID().uuidString)!
        let sample = Model(defaults: data)
        let time = Date()
        sample.shelf.tasks = [Todo(title: "Test", due: .timed(time))]
        sample.modes.screen = NSScreen.main!.displayKey
        let beacon = EdgeBeacon()
        beacon.update(sample, now: time)
        let ids = beacon.panelIDs
        precondition(ids.count == 1)
        beacon.update(sample, now: time.addingTimeInterval(2))
        precondition(ids == beacon.panelIDs)
        sample.privacy = true
        beacon.update(sample, now: time.addingTimeInterval(4))
        precondition(beacon.panelIDs.isEmpty)
        print("PASS selected display, beacon reuse and privacy")
    }

    private func checkTextRecognition() {
        let image = NSImage(size: NSSize(width: 660, height: 170), flipped: false) { area in
            NSColor.white.setFill()
            area.fill()
            ("KROMKA 123" as NSString).draw(
                at: NSPoint(x: 35, y: 46),
                withAttributes: [.font: NSFont.systemFont(ofSize: 74), .foregroundColor: NSColor.black])
            return true
        }
        let content = try! Parcel.image(image.tiffRepresentation!).recognize()
        precondition(content.contains("123"))
        print("PASS Vision OCR on local sample")
    }
}

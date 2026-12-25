import AppKit

final class TestDefaults: UserDefaults {
    private var values: [String: Any] = [:]
    override func set(_ value: Any?, forKey key: String) { values[key] = value }
    override func data(forKey key: String) -> Data? { values[key] as? Data }
    override func string(forKey key: String) -> String? { values[key] as? String }
}

extension App {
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

    func runChecks() {
        if ProcessInfo.processInfo.environment["QA_POCKET_LATENCY"] == "1" {
            measurePocketDrop()
            return
        }
        verifyPocketEdge()
        if ProcessInfo.processInfo.environment["QA_EDGE_ONLY"] == "1" {
            verifyNewViews()
            return
        }
        verifyGuideMenu()
        model.language = .ru
        let selection = statusMenu().item(withTitle: "Язык")!.submenu!
        selection.performActionForItem(at: selection.indexOfItem(withTitle: "English"))
        precondition(model.language == .en && AppLanguage.load(model.defaults) == .en)
        precondition(statusMenu().item(withTitle: "Language")?.submenu?.item(withTitle: "English")?.state == .on)
        print("PASS language menu selection, persistence and checked state")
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
        verifyProjectSites()
        verifyResourceBanners()
        precondition(Playback.isPlayback("Video Wake Lock") && Playback.isPlayback("Playing audio"))
        precondition(!Playback.isPlayback("PreventUserIdleSystemSleep"))
        precondition(Playback.matches("net.imput.helium.helper", "net.imput.helium"))
        precondition(!Playback.matches("net.imput.helium-other", "net.imput.helium"))
        precondition(!model.clips.enabled)
        model.clips.enabled = true
        model.shelf.folders = ["Demo", "Sandbox", "Docs", "Design", "Library", "Projects"].map { "/tmp/" + $0 }
        collect(remaining: Int(ProcessInfo.processInfo.environment["QA_SAMPLES"] ?? "2") ?? 2)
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
        store.endpoints.favorites = ["test"]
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

    func collect(remaining: Int) {
        if remaining > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + UsageHistory.interval + 0.01) { [self] in
                model.sample()
                collect(remaining: remaining - 1)
            }
            return
        }
        let previous = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let screen = NSScreen.main!
        model.connected = true
        model.calendarLabel = "Сегодня"
        model.agenda = [
            AgendaRow(time: "14:00", title: "Обсуждение инфраструктуры проекта"),
            AgendaRow(time: "16:30", title: "Планирование следующей недели"),
        ]
        let backdrop = NSPanel(
            contentRect: NSRect(
                x: screen.frame.minX, y: screen.visibleFrame.midY - 370,
                width: 390, height: 740), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
            defer: false)
        backdrop.backgroundColor = .white
        backdrop.hasShadow = false
        backdrop.level = .floating
        backdrop.ignoresMouseEvents = true
        backdrop.orderFrontRegardless()
        show(on: screen, manual: false)
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.1) { [self] in
            precondition(panel.isVisible && !panel.isKeyWindow)
            if previous != NSWorkspace.shared.frontmostApplication?.processIdentifier {
                precondition(!NSApp.isActive)
                print("Foreground changed externally, QA app still inactive")
            }
            precondition(panel.frame.minX == screen.frame.minX + 10)
            precondition(!model.typing)
            model.refresh()
            let stats = model.metrics.value
            precondition(stats.history.readings.count >= 2 && stats.availableRatio != nil)
            precondition(stats.cpu != nil && stats.ram != nil && stats.free != nil)
            for key in MediaKey.allCases {
                precondition(key.event(down: true) != nil && key.event(down: false) != nil)
            }
            print("PASS nonactivating window, position, CPU, RAM, volume, media event construction")
            let view = panel.contentView!
            let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: rep)
            let url = URL(fileURLWithPath: CommandLine.arguments[1])
            try! rep.representation(using: .png, properties: [:])!.write(to: url)
            backdrop.orderOut(nil)
            guard let scroll = findScroll(view) else {
                print("FAIL no scroll view")
                exit(1)
            }
            print("Viewport", scroll.contentView.bounds.height, "document", scroll.documentView?.frame.height ?? -1)
            precondition(!scroll.hasVerticalScroller || scroll.verticalScroller?.isHidden == true)
            let overflow = (scroll.documentView?.bounds.height ?? 0) - scroll.contentView.bounds.height
            precondition(overflow <= 1 || panel.frame.height >= screen.visibleFrame.height - 21)
            if overflow > 1 { scroll.documentView?.scroll(.init(x: 0, y: overflow)) }
            let inputY = scroll.convert(scroll.bounds, to: nil).minY + max(0, -overflow) + 28
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let click = NSEvent.mouseEvent(
                    with: type, location: .init(x: 85, y: inputY),
                    modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: panel.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
                NSApp.postEvent(click, atStart: false)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [self] in
                testInput()
            }
        }
    }

    func testInput() {
        print("Text input active", model.typing, "key", panel.isKeyWindow)
        guard model.typing, let editor = panel.firstResponder as? NSTextView else {
            print("FAIL field focus")
            exit(1)
        }
        editor.insertText("Демо", replacementRange: editor.selectedRange())
        editor.insertNewline(nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [self] in
            precondition(model.shelf.tasks.first?.title == "Демо")
            print("PASS click, focus, text, return")
            model.appearance.panel.hidden = [.player, .limits]
            model.shelf.tasks[0].title = "Проверить макет"
            model.shelf.addTask("Согласовать план", due: Deadline(Date().addingTimeInterval(-7200), timed: true))
            model.shelf.addTask("Созвон с командой", due: Deadline(Date().addingTimeInterval(86400), timed: true))
            model.shelf.addTask("Сверить смету", due: Deadline(Date(), timed: false))
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) { [self] in
                capture("tasks")
                let scroll = findScroll(panel.contentView!)!
                let y =
                    scroll.convert(scroll.bounds, to: nil).minY + scroll.contentView.bounds.height
                    - scroll.documentView!.frame.height + 24
                clickHeader(x: 330, fromTop: panel.frame.height - y)
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [self] in
                    verifyDeadline()
                }
            }
        }
    }

    private func verifyDeadline(remove: Bool = false) {
        guard model.scheduling == model.shelf.tasks.last?.id && model.busy,
            let window = NSApp.windows.first(where: { $0.isVisible && $0 != panel && $0.frame.height > 250 }),
            let view = window.contentView
        else {
            print("FAIL opening deadline", model.scheduling != nil, model.busy, panel.frame)
            exit(1)
        }
        let w = view.bounds.width
        let h = view.bounds.height
        func click(x: CGFloat, y: CGFloat) {
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let click = NSEvent.mouseEvent(
                    with: type, location: NSPoint(x: x, y: y),
                    modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
                NSApp.postEvent(click, atStart: false)
            }
        }
        if remove {
            let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: rep)
            let url = URL(fileURLWithPath: CommandLine.arguments[1] + ".custom.png")
            try! rep.representation(using: .png, properties: [:])!.write(to: url)
            click(x: 65, y: 43)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.48) { [self] in
                precondition(
                    model.scheduling == nil && model.shelf.tasks.last?.due == nil
                        && model.shelf.tasks.last?.reminder == nil)
                precondition(model.shelf.tasks.last?.title == "Проверить макет")
                print("PASS cleared deadline and preserved task")
                verifyBoard()
            }
            return
        }
        let allDay = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: allDay)
        let allDayURL = URL(fileURLWithPath: CommandLine.arguments[1] + ".day.png")
        try! allDay.representation(using: .png, properties: [:])!.write(to: allDayURL)
        click(x: w - 85, y: h - 70)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            click(x: 98, y: h - 351)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [self] in
            let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: rep)
            let url = URL(fileURLWithPath: CommandLine.arguments[1] + ".deadline.png")
            try! rep.representation(using: .png, properties: [:])!.write(to: url)
            click(x: w - 64, y: 43)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [self] in
                let due = model.shelf.tasks.last?.due
                print(
                    "Deadline saved", due?.label(at: Date()) ?? "none", "time", due?.hasTime == true, "closed",
                    model.scheduling == nil)
                guard let due, model.shelf.tasks.last?.reminder == .before(0), due.hasTime,
                    Calendar.current.isDateInTomorrow(due.date()), model.scheduling == nil
                else {
                    print("FAIL deadline save")
                    exit(1)
                }
                let id = model.shelf.tasks.last!.id
                model.setDeadline(id: id, due: due, reminder: .before(25))
                precondition(Model(defaults: model.defaults).shelf == model.shelf)
                precondition(TaskAlert(model.shelf.tasks.last!)?.fire == due.date().addingTimeInterval(-1500))
                print("PASS per-task reminder, custom lead and saved reminder")
                let scroll = findScroll(panel.contentView!)!
                let y =
                    scroll.convert(scroll.bounds, to: nil).minY + scroll.contentView.bounds.height
                    - scroll.documentView!.frame.height + 24
                clickHeader(x: 312, fromTop: panel.frame.height - y)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [self] in verifyDeadline(remove: true) }
            }
        }
    }

    private func verifyBoard() {
        precondition(Clip.safe("Привет, мир") && Clip.safe("https://example.com"))
        for value in [
            "123456", "Bearer demo", "https://example.com/?token=dummy", "пароль: тест", #"{"password":"demo"}"#,
        ] {
            precondition(!Clip.safe(value))
        }
        precondition(Clip(text: "let progress = current / total").symbol.hasPrefix("chevron"))
        if let image = NSImage(systemSymbolName: "photo", accessibilityDescription: nil)?.tiffRepresentation,
            let png = NSBitmapImageRep(data: image)?.representation(using: .png, properties: [:])
        {
            let sample = Clip(png: png)
            model.clips.ingest(sample)
            precondition(model.clips.thumbnail(sample.id, png) != nil)
            model.clips.change(sample, delete: true)
            precondition(model.clips.history.isEmpty)
            print("PASS thumbnail, deletion and sensitive sample rejection")
        }
        model.tools.endpoints.monitor = false
        model.tools.reload(.web)
        precondition(!model.tools.fetching.contains(.web))
        model.tools.endpoints.monitor = true
        for index in 0..<34 { model.clips.ingest(Clip(text: "Тест \(index)")) }
        precondition(model.clips.history.count == 30)
        model.clips.history = []
        model.clips.ingest(Clip(text: "https://example.com"))
        model.clips.ingest(Clip(text: "Проверить макеты мобильного экрана"))
        model.clips.ingest(Clip(text: "let progress = current / total"))
        model.clips.change(model.clips.history[0], delete: false)
        model.clips.ingest(Clip(text: "let progress = current / total"))
        precondition(model.clips.history.count == 3 && model.clips.history.first?.pinned == true)
        panel.navigate(1)
        precondition(model.page == 1 && model.active(.clipboard) && !model.stream.running)
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.5) { [self] in
            capture("tools")
            model.board.fold(.git)
            model.board.swapPage(.ssh)
            model.board.sizes[.devices] = .large
            model.board.move(.devices, to: .clipboard)
            precondition(Board.load(model.defaults) == model.board)
            model.board = Board()
            model.board.mini = true
            model.shelf.tasks[1].details = TaskDetails(
                tag: "Demo", importance: .high, cycle: .daily, steps: [Subtask(title: "Проверить повестку")])
            model.board.sizes[.tasks] = .large
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [self] in
                precondition(model.blocks == [.tasks] && !model.active(.player))
                capture("mini")
                model.board = Board()
                panel.navigate(0)
                print("PASS memory clipboard, pinning, both pages, widget settings and mini")
                continueChecks()
            }
        }
    }

    private func continueChecks() {
        model.scheduling = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [self] in
            model.appearance.panel.hidden = []
            model.expandedTasks = true
            model.shelf.tasks[0].done.toggle()
            let restored = Model(defaults: model.defaults)
            precondition(restored.shelf == model.shelf)
            for i in 1...60 { model.shelf.addTask("Тестовая задача " + String(i)) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [self] in
                testScroll()
            }
        }
    }

    private func findDropTarget(_ view: NSView) -> PocketFileTarget.Target? {
        if let target = view as? PocketFileTarget.Target { return target }
        for child in view.subviews {
            if let target = findDropTarget(child) { return target }
        }
        return nil
    }

    private func findScroll(_ view: NSView) -> NSScrollView? {
        if let scroll = view as? NSScrollView, !(scroll.documentView is NSTextView) { return scroll }
        for child in view.subviews {
            if let match = findScroll(child) { return match }
        }
        return nil
    }

    private func testScroll() {
        let view = panel.contentView!
        let scroll = findScroll(view)!
        precondition(scroll.documentView!.bounds.height > scroll.contentView.bounds.height)
        scroll.contentView.scroll(to: CGPoint(x: 0, y: 95))
        scroll.reflectScrolledClipView(scroll.contentView)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [self] in
            precondition(scroll.contentView.bounds.minY > 0)
            let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: rep)
            let url = URL(fileURLWithPath: CommandLine.arguments[1] + ".scroll.png")
            try! rep.representation(using: .png, properties: [:])!.write(to: url)
            print("PASS overflow scrolling without system indicator")
            clickHeader()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { [self] in
                verifyClock()
            }
        }
    }

    private func clickHeader(x: CGFloat = 55, fromTop: CGFloat = 34) {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let click = NSEvent.mouseEvent(
                with: type, location: .init(x: x, y: panel.frame.height - fromTop),
                modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: panel.windowNumber, context: nil, eventNumber: 2, clickCount: 1, pressure: 1)!
            NSApp.postEvent(click, atStart: false)
        }
    }

    private func capture(_ suffix: String) {
        let view = panel.contentView!
        let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: rep)
        let url = URL(fileURLWithPath: CommandLine.arguments[1] + "." + suffix + ".png")
        try! rep.representation(using: .png, properties: [:])!.write(to: url)
    }

    private func verifyClock() {
        precondition(model.settings == .clock && model.busy && !model.stream.running)
        model.appearance.clock = ClockStyle(
            twelve: true, seconds: true, size: .large, face: .mono,
            ink: .sky, dateLook: .full, side: .right)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.48) { [self] in
            capture("clock")
            model.fx.digits = false
            clickHeader(x: 300, fromTop: 296)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.48) { [self] in
                precondition(model.appearance.clock.face == .dot)
                precondition(Appearance.load(model.defaults).clock == model.appearance.clock)
                capture("dot")
                model.appearance.clock.twelve = false
                model.appearance.clock.seconds = false
                model.appearance.clock.side = .below
                model.appearance.clock.ink = .mint
                verifyDot()
            }
        }
    }

    private func verifyDot() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.48) { [self] in
            capture("dot24")
            print("PASS DOT click, saved font, 12h with seconds and 24h without seconds")
            verifyFaces(0)
        }
    }

    private func verifyFaces(_ i: Int) {
        let faces: [ClockFace] = [.led, .pixel, .retro, .outline]
        if i == faces.count {
            model.appearance.clock.face = .dot
            model.appearance.clock.dateStyle = DateOptions(face: .dot, size: .regular, ink: .mint, match: true)
            model.appearance.clock.side = .right
            model.appearance.clock.seconds = false
            model.settings = .date
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [self] in
                capture("date")
                precondition(Appearance.load(model.defaults).clock == model.appearance.clock)
                print("PASS clock and date styles persisted")
                model.appearance.clock.resetDate()
                model.appearance.clock.side = .below
                verifyOtherSettings()
            }
            return
        }
        let face = faces[i]
        model.appearance.clock = ClockStyle(
            twelve: true, seconds: true, size: .large, face: face,
            ink: [.gold, .mint, .peach, .sky][i], dateLook: .full, side: .right)
        model.appearance.clock.dateStyle = DateOptions(
            face: DateFace.allCases[i], size: .large, ink: .white, match: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [self] in
            capture("face" + String(i))
            verifyFaces(i + 1)
        }
    }

    private func verifyOtherSettings() {
        model.appearance.clock.twelve = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [self] in
            model.fx.digits = true
            model.appearance.clock.seconds = true
            model.appearance.clock.face = .rounded
            model.appearance.clock.side = .below
            model.appearance.clock.ink = .violet
            model.appearance.panel.accent = .violet
            model.appearance.panel.glass = .light
            model.appearance.panel.toggle(.player)
            model.appearance.panel.toggle(.calendar)
            model.settings = .panel
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.48) { [self] in
                capture("panel-en")
                model.language = .ru
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [self] in
                    capture("panel")
                    precondition(statusMenu().item(withTitle: "Язык") != nil)
                    checkEffects()
                }
            }
        }
    }

    private func checkEffects() {
        model.settings = .effects
        model.fx.theme = .midnight
        model.fx.chart = .rings
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [self] in
            capture("effects")
            clickHeader(x: 140, fromTop: 212)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [self] in
                capture("motion")
                clickHeader(x: panel.frame.width - 48)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [self] in
                    precondition(model.settings == nil)
                    verifyPreferences()
                }
            }
        }
    }

    private func verifyPreferences() {
        let saved = Model(defaults: model.defaults)
        precondition(saved.language == .ru && saved.fx == model.fx)
        capture("rings")
        precondition(saved.appearance == model.appearance && saved.shelf == model.shelf)
        precondition(!saved.shows(.player) && !saved.shows(.calendar))
        precondition(!model.stream.running)
        model.appearance.panel.hidden = Set(SectionID.allCases)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [self] in
            capture("minimal")
            precondition(panel.frame.height < 180)
            clickHeader()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) { [self] in
                precondition(model.settings == .clock)
                finishChecks(saved: saved.shelf)
            }
        }
    }

    private func finishChecks(saved: Shelf) {
        model.appearance = Appearance()
        precondition(model.shelf == saved)
        print("PASS click clock, settings, style persistence, hidden player stopped, all hidden, reset kept shelf")
        dismiss()
        precondition(!panel.isVisible && !model.stream.running && model.media == nil)
        print("PASS local task storage, dismiss")
        checkTextRecognition()
        verifyBeacon()
        verifyNewViews()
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
    private func verifyPocketEdge() {
        let screen = NSScreen.main!
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let file = URL(fileURLWithPath: CommandLine.arguments[1])
        let second = file.deletingLastPathComponent().appendingPathComponent("sample.txt")
        let p = NSPoint(x: screen.frame.minX + 1, y: screen.visibleFrame.maxY - 36)
        func track(_ down: Bool, _ time: Double) -> Bool {
            trackFile(at: p, on: screen, pressed: down, now: time, board: board)
        }
        model.modes.right = false
        board.setString("file:///tmp/ordinary-text", forType: .string)
        precondition(!track(true, 0))
        precondition(!track(false, 0.1))
        board.clearContents()
        precondition(board.writeObjects([file as NSURL, second as NSURL]))
        precondition(!track(false, 0.2))
        precondition(!trackFile(at: p, on: nil, pressed: true, now: 0.3, board: board))
        model.privacy = true
        precondition(!track(true, 0.4))
        model.privacy = false
        precondition(track(true, 0.5))
        precondition(panel.isVisible && model.drawer == .tray && model.waitingForFile && !model.stream.running)
        precondition(model.tray.items.isEmpty)
        precondition(track(false, 0.6) && track(false, 1))
        precondition(!panel.isVisible && model.drawer == nil && model.tray.items.isEmpty)
        precondition(!track(true, 1.1))  // No new drag generation.
        _ = track(false, 1.2)
        board.clearContents()
        precondition(board.writeObjects([file as NSURL, second as NSURL]))
        precondition(track(true, 2))
        precondition(model.dropEdgeFiles(board))
        precondition(Set(model.tray.items) == Set([.file(file), .file(second)]))
        precondition(!track(false, 2.1) && !model.waitingForFile && model.drawer == .tray)
        model.tray = Tray()
        for n in 1..<Tray.capacity { precondition(model.tray.add(.text("Item \(n)"))) }
        let existing = model.tray.items
        precondition(!model.dropEdgeFiles(board) && model.tray.items == existing)
        model.tray = Tray()
        dismiss()
        print("PASS file edge: off-centre, cancellation, stale drag, no monitor, privacy, multiple files")
        board.clearContents()
        board.setString("Pocket sample", forType: .string)
        model.privacy = true
        performShortcut(.paste, pasteboard: board)
        precondition(!panel.isVisible && model.tray.items.isEmpty)
        model.privacy = false
        performShortcut(.pocket)
        precondition(model.drawer == .tray && panel.isVisible)
        performShortcut(.pocket)
        precondition(!panel.isVisible)
        performShortcut(.paste, pasteboard: board)
        precondition(panel.isVisible && model.tray.items == [.text("Pocket sample")])
        performShortcut(.search)
        precondition(model.drawer == .search)
        performShortcut(.panel)
        precondition(!panel.isVisible)
        model.tray = Tray()
        model.updateHotkey = { action, _ in action != .search }
        model.setShortcut(.paste, enabled: true)
        model.setShortcut(.search, enabled: true)
        precondition(model.activeKeys == [.paste] && model.unavailableKeys == [.search])
        model.setShortcut(.paste, enabled: false)
        precondition(model.activeKeys.isEmpty)
        model.unavailableKeys.removeAll()
        print("PASS hotkeys: independent conflicts, open, paste, search, toggle and privacy")
    }

    private func verifyNewViews() {
        model.language = .ru
        model.appearance.panel.hidden = [.limits, .player, .metrics]
        model.shelf = Shelf(apps: [], folders: ["/tmp/Кромка", "/tmp/NewsRoom"])
        model.workspace.select("/tmp/Кромка")
        model.workspace.projects["/tmp/Кромка"] = Project(note: "Сверить отступы в мини-режиме")
        model.shelf.addTask("Обновить скриншоты", project: model.workspace.selected)
        model.shelf.addTask("Проверить светлую тему", project: model.workspace.selected)
        model.shelf.addTask("Другая задача", project: "/tmp/NewsRoom")
        precondition(model.currentTasks.count == 2)
        model.modes.right = true
        let screen = NSScreen.main!
        let start = ProcessInfo.processInfo.systemUptime
        show(on: screen, manual: false)
        print("Warm show ms", (ProcessInfo.processInfo.systemUptime - start) * 1000)
        precondition(panel.frame.maxX == screen.frame.maxX - 10)
        let restored = Model(defaults: model.defaults)
        precondition(restored.workspace == model.workspace && restored.modes.right)
        model.tools.repos["/tmp/Кромка"] = RepoState(branch: "feature/mini", changes: 3, ahead: 1)
        let states: [(String, () -> Void)] = [
            ("project", {}),
            ("pocket-click", { self.clickHeader(x: 32, fromTop: 75) }),
            (
                "pocket-edge",
                {
                    self.dismiss()
                    let spot = NSPoint(x: screen.frame.maxX - 1, y: screen.visibleFrame.midY - 160)
                    precondition(self.showPocketForFile(on: screen, at: spot))
                    precondition(
                        self.model.drawer == .tray && self.panel.frame.contains(.init(x: spot.x - 12, y: spot.y)))
                }
            ),
            (
                "edge-accepted",
                {
                    let board = NSPasteboard.withUniqueName()
                    defer { board.releaseGlobally() }
                    let url = URL(fileURLWithPath: CommandLine.arguments[1])
                    precondition(board.writeObjects([url as NSURL]) && self.model.dropEdgeFiles(board))
                }
            ),
            (
                "meeting",
                {
                    self.model.agenda = [
                        AgendaRow(
                            time: "15:30", title: "Обсуждение релиза", start: Date().addingTimeInterval(180),
                            end: Date().addingTimeInterval(1200), join: URL(string: "https://meet.google.com/demo"))
                    ]
                }
            ),
            (
                "settings3",
                {
                    self.model.drawer = .modes
                    self.model.artifact = URL(fileURLWithPath: CommandLine.arguments[1])
                    self.model.artifactDate = .distantPast
                    self.model.checkArtifact()
                }
            ),
            (
                "links",
                {
                    precondition(self.model.artifactChanged)
                    self.model.artifact = nil
                    self.model.artifactChanged = false
                    self.model.drawer = .projects
                }
            ),
            ("search", { self.model.drawer = .search }),
            (
                "pocket-empty",
                {
                    self.model.drawer = .tray
                    self.model.pocketDraft = "Черновик"
                    self.model.drawer = nil
                    precondition(self.model.pocketDraft == "Черновик")
                    self.model.pocketDraft = ""
                    self.model.drawer = .tray
                }
            ),
            (
                "tray",
                {
                    let file = URL(fileURLWithPath: CommandLine.arguments[1])
                    precondition(
                        self.model.receive([
                            NSItemProvider(object: "Проверить сборку" as NSString),
                            NSItemProvider(object: file as NSURL),
                        ]))
                }
            ),
            (
                "pocket-en",
                {
                    let paste = NSPasteboard.withUniqueName()
                    defer { paste.releaseGlobally() }
                    paste.setString("https://example.org/demo", forType: .string)
                    self.model.pastePocket(paste)
                    precondition(self.model.tray.items.first == .text("https://example.org/demo"))
                    paste.clearContents()
                    let image = try! Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
                    paste.setData(image, forType: .png)
                    self.model.pastePocket(paste)
                    precondition(self.model.tray.items.first == .image(image))
                    paste.clearContents()
                    let file = URL(fileURLWithPath: "/tmp/Demo.pdf")
                    paste.writeObjects([file as NSURL])
                    self.model.pastePocket(paste)
                    precondition(self.model.tray.items.first == .file(file))
                    self.model.pocketDraft = "Long note with a really long line of text to test layout"
                    precondition(self.model.addPocketNote() && self.model.pocketDraft.isEmpty)
                    self.model.language = .en
                    precondition(tr("Карман") == "Pocket")
                    print("PASS pocket pasteboard text, image, file, draft and language")
                }
            ),
            (
                "audio",
                {
                    self.model.language = .ru
                    self.model.drawer = .audio
                }
            ),
            ("focus", { self.model.startFocus(self.model.currentTasks.first?.id) }),
            (
                "private",
                {
                    self.model.privacy = true
                    precondition(self.model.blocks.isEmpty)
                }
            ),
        ]
        func step(_ i: Int) {
            guard i < states.count else {
                self.dismiss()
                print("PASS project persistence, drawer states, focus, privacy and right edge")
                NSApp.terminate(nil)
                return
            }
            states[i].1()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) {
                if states[i].0 == "pocket-click" {
                    precondition(self.model.drawer == .tray && self.model.busy)
                    self.panel.escape()
                    precondition(self.model.drawer == nil)
                    print("PASS Pocket entry from page bar and escape")
                }
                if states[i].0 == "pocket-edge" {
                    self.capture("file-drop")
                    print("Drop height", self.panel.frame.height, "pending", self.model.waitingForFile)
                    fflush(stdout)
                    precondition(self.panel.frame.height == PanelLayout.dropHeight)
                    let view = self.panel.contentView!
                    let target = self.findDropTarget(view)!
                    let bounds = target.convert(target.bounds, to: view)
                    precondition(target.registeredDraggedTypes.contains(.fileURL))
                    print("Pocket drop bounds", bounds, view.bounds)
                    fflush(stdout)
                    precondition(bounds.contains(view.bounds.insetBy(dx: 1, dy: 1)))
                }
                if states[i].0 == "edge-accepted" {
                    precondition(self.model.drawer == .tray && !self.model.waitingForFile)
                    self.capture("pocket-after")
                    print("Expanded height", self.panel.frame.height)
                    fflush(stdout)
                    precondition(self.panel.frame.height > 260)
                    self.model.tray = Tray()
                    self.dismiss()
                    self.show(on: screen, manual: false)
                }
                if states[i].0 == "meeting" {
                    precondition(self.model.calendarRows(at: Date()).isEmpty)
                    self.model.nowEnabled = false
                    precondition(self.model.calendarRows(at: Date()).count == 1)
                    self.model.nowEnabled = true
                }
                if states[i].0 == "project", let scroll = self.findScroll(self.panel.contentView!) {
                    let gap = scroll.contentView.bounds.height - (scroll.documentView?.bounds.height ?? 0)
                    print("Reopen bottom gap", gap)
                    precondition(gap < 30)
                }
                if states[i].0 == "tray" {
                    precondition(self.model.tray.items.contains(.text("Проверить сборку")))
                    precondition(self.model.tray.items.contains(.file(URL(fileURLWithPath: CommandLine.arguments[1]))))
                    print("PASS native text and file providers")
                }
                self.capture(states[i].0)
                step(i + 1)
            }
        }
        step(0)
    }
}

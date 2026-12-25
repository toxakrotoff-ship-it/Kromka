import AppKit

extension App {
    func sampleAndShowPanel(remaining: Int) {
        if remaining > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + UsageHistory.interval + 0.01) { [self] in
                model.sample()
                sampleAndShowPanel(remaining: remaining - 1)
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
            capture(of: view)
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
            postClick(in: panel, x: 85, y: inputY)
            Task { await testInput() }
        }
    }

    private func waitForInput(_ step: String, until ready: () -> Bool) async {
        let deadline = ContinuousClock.now + .seconds(2)
        while !ready() {
            guard ContinuousClock.now < deadline else {
                print("FAIL task input:", step, "key", panel.isKeyWindow, "typing", model.typing)
                exit(1)
            }
            try? await Task.sleep(for: .milliseconds(20))
        }
    }

    private func testInput() async {
        await waitForInput("field focus") { model.typing && panel.firstResponder is NSTextView }
        guard let editor = panel.firstResponder as? NSTextView else { preconditionFailure("Lost task field focus") }
        editor.insertText("Демо", replacementRange: editor.selectedRange())
        await waitForInput("draft update") { model.draft == "Демо" }
        editor.insertNewline(nil)
        await waitForInput("submit") { !model.shelf.tasks.isEmpty }
        precondition(model.shelf.tasks.first?.title == "Демо")
        print("PASS click, focus, text, return")
        model.appearance.panel.hidden = [.player, .limits]
        model.shelf.tasks[0].title = "Проверить макет"
        model.shelf.addTask("Согласовать план", due: Deadline(Date().addingTimeInterval(-7200), timed: true))
        model.shelf.addTask("Созвон с командой", due: Deadline(Date().addingTimeInterval(86400), timed: true))
        model.shelf.addTask("Сверить смету", due: Deadline(Date(), timed: false))
        try? await Task.sleep(for: .seconds(1.1))
        capture("tasks")
        clickLastTask(x: 330)
        try? await Task.sleep(for: .seconds(1))
        verifyDeadline()
    }

    private func clickLastTask(x: CGFloat) {
        let scroll = findScroll(panel.contentView!)!
        let y =
            scroll.convert(scroll.bounds, to: nil).minY + scroll.contentView.bounds.height
            - scroll.documentView!.frame.height + 24
        clickHeader(x: x, fromTop: panel.frame.height - y)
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
            postClick(in: window, x: x, y: y)
        }
        if remove {
            capture("custom", of: view)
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
        capture("day", of: view)
        click(x: w - 85, y: h - 70)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            click(x: 98, y: h - 351)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [self] in
            capture("deadline", of: view)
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
                clickLastTask(x: 312)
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
                verifyTaskOverflow()
            }
        }
    }

    private func verifyTaskOverflow() {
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

    private func testScroll() {
        let view = panel.contentView!
        let scroll = findScroll(view)!
        precondition(scroll.documentView!.bounds.height > scroll.contentView.bounds.height)
        scroll.contentView.scroll(to: CGPoint(x: 0, y: 95))
        scroll.reflectScrolledClipView(scroll.contentView)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [self] in
            precondition(scroll.contentView.bounds.minY > 0)
            capture("scroll", of: view)
            print("PASS overflow scrolling without system indicator")
            clickHeader()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { [self] in
                verifyClock()
            }
        }
    }
}

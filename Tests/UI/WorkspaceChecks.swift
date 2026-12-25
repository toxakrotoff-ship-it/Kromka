import AppKit

extension App {
    private func findDropTarget(_ view: NSView) -> PocketFileTarget.Target? {
        if let target = view as? PocketFileTarget.Target { return target }
        for child in view.subviews {
            if let target = findDropTarget(child) { return target }
        }
        return nil
    }

    func verifyWorkspaceViews() {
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

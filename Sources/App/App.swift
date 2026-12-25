import AppKit
import SwiftUI

final class EdgePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    var escape: () -> Void = {}
    var navigate: (Int) -> Void = { _ in }
    private var horizontal: CGFloat = 0
    private var vertical: CGFloat = 0
    private var switched = false
    private var lastScroll: TimeInterval = 0
    override func cancelOperation(_ sender: Any?) { escape() }
    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown && event.keyCode == 53 {
            escape()
            return
        }
        if event.type == .swipe && abs(event.deltaX) > abs(event.deltaY) {
            navigate(event.deltaX < 0 ? 1 : 0)
            return
        }
        if event.type == .scrollWheel && event.hasPreciseScrollingDeltas && event.momentumPhase.isEmpty {
            if event.phase.contains(.began) || event.timestamp - lastScroll > 0.4 {
                horizontal = 0
                vertical = 0
                switched = false
            }
            lastScroll = event.timestamp
            horizontal += event.scrollingDeltaX
            vertical += abs(event.scrollingDeltaY)
            if abs(horizontal) > 1.65 * vertical && abs(horizontal) > 5 {
                if abs(horizontal) > 55 && !switched {
                    switched = true
                    navigate(horizontal < 0 ? 1 : 0)
                }
                return
            }
        }
        super.sendEvent(event)
    }
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
            let key = event.charactersIgnoringModifiers,
            let action = ["c": "copy:", "v": "paste:", "x": "cut:", "a": "selectAll:", "z": "undo:"][key],
            NSApp.sendAction(NSSelectorFromString(action), to: nil, from: self)
        {
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}
final class ShelfView: NSHostingView<Dashboard> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor final class App: NSObject, NSApplicationDelegate {
    #if KROMKA_RELEASE
        private let updates = UpdateMenu()
    #endif
    private var item: NSStatusItem?
    var openGuideURL: (URL) -> Void = { NSWorkspace.shared.open($0) }
    private let shortcut = PanelShortcut()
    private var trigger = EdgeTrigger()
    private let fileEdge = PocketEdge()
    private let dragBoard = NSPasteboard(name: .drag)
    private var lastDrag = 0
    private var trackingPress = false
    private var releaseAt: TimeInterval?
    private let beacon = EdgeBeacon()
    private var timer: Timer?
    private var idleMonitor: Any?
    private var trackingMenus = Set<ObjectIdentifier>()

    @objc private func menuTracking(_ notification: Notification) {
        guard let menu = notification.object as? NSMenu else { return }
        let key = ObjectIdentifier(menu)
        if notification.name == NSMenu.didBeginTrackingNotification {
            trackingMenus.insert(key)
        } else {
            trackingMenus.remove(key)
        }
    }

    private var previousPoint = CGPoint.zero
    private var stationarySince: TimeInterval = 0
    private var lastPlayback: TimeInterval = 0
    private var grace: TimeInterval = 0
    #if QA
        let model = Model(defaults: TestDefaults(suiteName: "Kromka.QA." + UUID().uuidString)!)
    #else
        let model = Model()
    #endif
    let panel = EdgePanel(
        contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
        backing: .buffered, defer: false)

    func applicationDidFinishLaunching(_ notification: Notification) {
        // A pop-up menu can extend beyond the panel, past its normal auto-hide boundary.
        for name in [NSMenu.didBeginTrackingNotification, NSMenu.didEndTrackingNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(menuTracking(_:)), name: name, object: nil)
        }
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        lastDrag = dragBoard.changeCount
        fileEdge.entered = { [weak self] screen, point in
            self?.showPocketForFile(on: screen, at: point) ?? false
        }
        fileEdge.dropped = { [weak self] board in self?.model.dropEdgeFiles(board) ?? false }
        model.hide = { [weak self] in self?.dismiss() }
        panel.navigate = { [weak self] to in
            guard let self, !self.model.board.mini && self.model.page != to else { return }
            self.model.switchPage(to)
        }
        panel.escape = { [weak self] in
            guard let self else { return }
            if self.model.drawer != nil {
                self.model.drawer = nil
            } else if self.model.scheduling != nil {
                self.model.scheduling = nil
            } else if self.model.settings != nil {
                self.model.settings = nil
            } else {
                self.dismiss()
            }
        }
        model.fit = { [weak self] content, viewport in
            self?.fit(content: content, viewport: viewport)
        }
        model.sample()

        #if QA
            runChecks()
        #else
            shortcut.action = { [weak self] command in self?.performShortcut(command) }
            model.installShortcuts(shortcut)
            model.tools.monitor.start(model.tools)
            model.alerts.revealResource = { [weak self] section in
                guard let self else { return }
                self.model.drawer = nil
                self.model.settings = nil
                self.model.editing = false
                self.model.highlightedTask = nil
                self.model.highlightedResource = section
                self.model.page = self.model.board.second.contains(section) ? 1 : 0
                self.reveal()
                self.grace = ProcessInfo.processInfo.systemUptime + 5
            }
            model.clips.start(!model.privacy && model.shows(.clipboard))
            model.backgroundRefresh()
            model.alerts.revealTask = { [weak self] id in self?.openReminder(id) }
            model.alerts.applyAction = { [weak self] action, request in
                self?.model.shelf.apply(action, to: request) ?? false
            }
            model.alerts.start(
                model.shelf.tasks,
                prompt: CommandLine.arguments.contains("--enable-reminders")
                    || (model.shows(.web) && model.tools.endpoints.monitor && model.tools.notifyWeb
                        && !model.tools.endpoints.hosts.isEmpty)
                    || (model.shows(.ssh) && model.tools.endpoints.sshMonitor && model.tools.notifySSH
                        && !model.tools.endpoints.favorites.isEmpty)
            )
            if CommandLine.arguments.contains("--test-reminder") { model.alerts.preview() }
            NSWorkspace.shared.notificationCenter.addObserver(
                self, selector: #selector(refreshReminders),
                name: NSWorkspace.didWakeNotification, object: nil)
            NotificationCenter.default.addObserver(
                self, selector: #selector(refreshReminders),
                name: .NSSystemTimeZoneDidChange, object: nil)
            item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            item?.menu = statusMenu()
            model.languageChanged = { [weak self] in
                guard let self else { return }
                self.item?.menu = self.statusMenu()
                self.model.alerts.refreshLanguage()
            }
            let samples = Timer(
                timeInterval: UsageHistory.interval, target: self, selector: #selector(sampleUsage), userInfo: nil,
                repeats: true)
            samples.tolerance = 0.15
            RunLoop.main.add(samples, forMode: .common)
            watchMovement()
            NotificationCenter.default.addObserver(
                self, selector: #selector(dismiss),
                name: NSApplication.didChangeScreenParametersNotification, object: nil)
        #endif
    }

    func statusMenu() -> NSMenu {
        if item?.button?.image == nil {
            item?.button?.image = NSImage(systemSymbolName: "sidebar.left", accessibilityDescription: tr("Кромка"))
        }
        item?.button?.setAccessibilityLabel(tr("Кромка"))
        item?.button?.toolTip = tr("Кромка")
        let menu = NSMenu()
        menu.addItem(withTitle: tr("Показать панель"), action: #selector(reveal), keyEquivalent: "").target =
            self
        menu.addItem(withTitle: tr("Мини-режим"), action: #selector(toggleMini), keyEquivalent: "m").target = self
        menu.addItem(withTitle: tr("Оформление…"), action: #selector(customize), keyEquivalent: ",").target = self
        let languages = NSMenu()
        for language in AppLanguage.allCases {
            let option = languages.addItem(
                withTitle: language.title, action: #selector(chooseLanguage(_:)), keyEquivalent: "")
            option.target = self
            option.representedObject = language.rawValue
            option.state = language == model.language ? .on : .off
        }
        let languageItem = menu.addItem(withTitle: tr("Язык"), action: nil, keyEquivalent: "")
        languageItem.image = NSImage(systemSymbolName: "globe", accessibilityDescription: nil)
        languageItem.submenu = languages
        let guide = menu.addItem(withTitle: tr("Руководство"), action: #selector(openGuide), keyEquivalent: "")
        guide.target = self
        guide.image = NSImage(systemSymbolName: "book", accessibilityDescription: nil)
        menu.addItem(withTitle: tr("Тестовое уведомление"), action: #selector(TaskAlerts.preview), keyEquivalent: "")
            .target = model.alerts
        #if KROMKA_RELEASE
            updates.install(in: menu, statusButton: item?.button)
        #endif
        menu.addItem(.separator())
        menu.addItem(
            withTitle: tr("Выйти из Кромки"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        return menu
    }

    @objc private func chooseLanguage(_ sender: NSMenuItem) {
        guard let key = sender.representedObject as? String, let language = AppLanguage(rawValue: key) else { return }
        model.language = language
    }

    @objc private func openGuide() {
        let language = Localization.shared.language.rawValue
        guard let url = URL(string: "https://toxakrotoff-ship-it.github.io/Kromka/guide/\(language)/") else { return }
        openGuideURL(url)
    }

    @objc private func toggleMini() {
        model.settings = nil
        model.editing = false
        model.highlightedResource = nil
        model.board.mini.toggle()
        reveal()
    }

    @objc private func sampleUsage() {
        model.sample()
        model.checkArtifact()
        let hour = Calendar.current.component(.hour, from: Date())
        if hour != model.hour { model.hour = hour }
        model.backgroundRefresh()
        beacon.update(model, now: Date())
        if panel.isVisible {
            model.refresh()
        } else if timer == nil && previousPoint != NSEvent.mouseLocation {
            watchMovement()
        }
    }

    private func watchMovement() {
        if let monitor = idleMonitor {
            NSEvent.removeMonitor(monitor)
            idleMonitor = nil
        }
        guard timer == nil else { return }
        stationarySince = ProcessInfo.processInfo.systemUptime
        let poll = Timer(timeInterval: 0.085, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        poll.tolerance = 0.012
        timer = poll
        RunLoop.main.add(poll, forMode: .common)
        tick()
    }

    private func waitForMovement() {
        guard idleMonitor == nil else { return }
        idleMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDown, .leftMouseDragged]) {
            [weak self] _ in
            self?.watchMovement()
        }
        if idleMonitor != nil {
            timer?.invalidate()
            timer = nil
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        reveal()
        return true
    }

    @objc private func refreshReminders() {
        model.alerts.sync(model.shelf.tasks)
    }

    private func openReminder(_ id: UUID) {
        model.drawer = nil
        model.highlightedResource = nil
        model.settings = nil
        model.editing = false
        guard model.shelf.tasks.contains(where: { $0.id == id }) else {
            reveal()
            return
        }
        if !model.board.mini { model.page = model.board.second.contains(.tasks) ? 1 : 0 }
        model.highlightedTask = id
        reveal()
        grace = ProcessInfo.processInfo.systemUptime + 5
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.5) { [weak self] in
            if self?.model.highlightedTask == id { self?.model.highlightedTask = nil }
        }
    }

    @objc func customize() {
        model.customize(.panel)
        reveal()
    }

    func performShortcut(_ command: PanelAction, pasteboard: NSPasteboard = .general) {
        guard !model.modal, model.scheduling == nil else { return }
        if command == .panel {
            if panel.isVisible { dismiss() } else { reveal() }
            return
        }
        guard !model.privacy, model.modes.focus == nil, !model.editing else { return }
        let target: Drawer = command == .search ? .search : .tray
        if panel.isVisible && model.drawer == target && command != .paste {
            dismiss()
            return
        }
        model.settings = nil
        model.drawer = target
        model.message = ""
        if command == .paste { model.pastePocket(pasteboard) }
        if !panel.isVisible { reveal() }
        panel.makeKey()
    }

    @objc func reveal() {
        if let screen = NSScreen.screens.first(where: { $0.displayKey == model.modes.screen }) ?? NSScreen.screens
            .first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main
        {
            show(on: screen, manual: true)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.stopMedia()
    }

    private var resizingTo: CGFloat?
    private func fit(content: CGFloat, viewport: CGFloat) {
        guard panel.isVisible, !model.waitingForFile, content > 0, viewport > 0, let screen = panel.screen else { return }
        let available = screen.visibleFrame
        var frame = panel.frame
        let target = PanelLayout.fitted(
            screen: available.height, current: frame.height, content: content, viewport: viewport)
        guard abs(frame.height - target) > 0.5, resizingTo != target else { return }
        let center = panel.isKeyWindow || model.busy ? frame.maxY - target : round(available.midY - target / 2)
        frame.origin.y = max(available.minY + 10, min(available.maxY - target - 10, center))
        frame.size.height = target
        // The compact file target has no room for a row. Show the list on the first layout pass.
        let expandingDrop = model.drawer == .tray && panel.frame.height <= PanelLayout.dropHeight
        if !expandingDrop && model.fx.resize && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            resizingTo = target
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.17
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().setFrame(frame, display: true)
            } completionHandler: { [weak self] in
                DispatchQueue.main.async {
                    if self?.resizingTo == target { self?.resizingTo = nil }
                }
            }
        } else {
            panel.setFrame(frame, display: true)
        }
        panel.invalidateShadow()
    }

    func show(on screen: NSScreen, manual: Bool, fileY: CGFloat? = nil) {
        let frame = screen.visibleFrame
        refreshReminders()
        beacon.clear()
        if let front = NSWorkspace.shared.frontmostApplication,
            front.processIdentifier != ProcessInfo.processInfo.processIdentifier
        {
            model.clips.target = front
        }
        model.visible = true
        model.refreshBoard()
        let height =
            model.drawer == .tray
            ? min(fileY == nil ? 380 : PanelLayout.dropHeight, frame.height - 20)
            : PanelLayout.height(
                screen: frame.height,
                events: model.connected ? max(1, model.agenda.count) : 0, tasks: model.shelf.tasks.count)
        let origin = NSPoint(
            x: model.modes.right ? screen.frame.maxX - PanelLayout.width - 10 : screen.frame.minX + 10,
            y: max(frame.minY + 10, min(frame.maxY - height - 10, round((fileY ?? frame.midY) - height / 2))))
        let now = ProcessInfo.processInfo.systemUptime
        lastPlayback = now
        grace = now + (manual ? 2.5 : 0.15)
        let initial = NSRect(origin: origin, size: NSSize(width: PanelLayout.width, height: height))
        if fileY != nil {
            // Supersede any in-flight resize from the previous page before placing the drop target.
            resizingTo = nil
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0
                panel.animator().setFrame(initial, display: false)
            }
        }
        panel.setFrame(initial, display: false)
        if !(panel.contentView is ShelfView) {
            let view = ShelfView(rootView: Dashboard(m: model))
            view.sizingOptions = []
            view.autoresizingMask = [.width, .height]
            panel.contentView = view
        }
        if fileY == nil && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion && !panel.isVisible {
            if model.fx.spring, let view = panel.contentView {
                view.wantsLayer = true
                let movement = CASpringAnimation(keyPath: "transform.translation.x")
                movement.fromValue = model.modes.right ? 26 : -26
                movement.toValue = 0
                movement.mass = 1
                movement.stiffness = 370
                movement.damping = 28
                movement.duration = movement.settlingDuration
                view.layer?.add(movement, forKey: "appearance")
            }
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.14
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().alphaValue = 1
            }
        } else {
            panel.alphaValue = 1
            panel.orderFrontRegardless()
        }
        panel.invalidateShadow()
        model.presentation += 1
        #if !QA
            if timer == nil { watchMovement() }
        #endif
    }

    @objc func dismiss() {
        fileEdge.clear()
        releaseAt = nil
        model.visible = false
        model.drawer = nil
        model.skipped.removeAll()
        panel.makeFirstResponder(nil)
        panel.orderOut(nil)
        model.scheduling = nil
        model.highlightedTask = nil
        model.since = Date()
        model.expandedTasks = false
        model.highlightedResource = nil
        model.settings = nil
        model.stopMedia()
        model.typing = false
        model.editing = false
        model.modal = false
        model.message = ""
        model.accessNotice = false
        beacon.clear()
        trigger.dismissed()
    }

    @discardableResult
    func showPocketForFile(on screen: NSScreen, at point: CGPoint) -> Bool {
        guard model.allowsPocketDrop, model.preferredScreen.map({ $0 == screen }) ?? true,
            model.drawer == nil || model.drawer == .tray
        else { return false }
        if panel.isVisible && model.drawer == .tray { return true }
        model.drawer = .tray
        model.waitingForFile = true
        releaseAt = nil
        show(on: screen, manual: false, fileY: point.y)
        return true
    }

    // The drag pasteboard may still advertise the previous file after mouse-up.
    // Use a fresh generation for the fast path and AppKit's draggingEntered for the actual target.
    func trackFile(
        at point: CGPoint, on screen: NSScreen?, pressed: Bool, now: TimeInterval,
        board: NSPasteboard
    ) -> Bool {
        if !pressed {
            if trackingPress {
                lastDrag = board.changeCount
                trackingPress = false
                fileEdge.clear()
            }
            if model.waitingForFile {
                if releaseAt == nil { releaseAt = now }
                if now - (releaseAt ?? now) >= 0.25 { dismiss() }
                return true
            }
            return false
        }
        trackingPress = true
        releaseAt = nil
        guard let screen, model.allowsPocketDrop,
            model.drawer == nil || model.drawer == .tray
        else {
            fileEdge.clear()
            return false
        }
        let strip = EdgeTrigger.fileStrip(screen: screen.frame, visible: screen.visibleFrame, right: model.modes.right)
        if strip.insetBy(dx: -100, dy: 0).contains(point) {
            fileEdge.arm(strip)
            if strip.contains(point), board.changeCount != lastDrag, board.types?.contains(.fileURL) == true {
                return showPocketForFile(on: screen, at: point)
            }
        } else {
            fileEdge.clear()
        }
        return false
    }

    @objc func tick() {
        let point = NSEvent.mouseLocation
        let now = ProcessInfo.processInfo.systemUptime
        let pressed = NSEvent.pressedMouseButtons & 1 != 0
        let screen = NSScreen.screens.first { $0.frame.contains(point) }
        let allowed = model.preferredScreen.map { $0 == screen } ?? true
        if trackFile(at: point, on: allowed ? screen : nil, pressed: pressed, now: now, board: dragBoard) { return }
        if !panel.isVisible {
            if point != previousPoint {
                previousPoint = point
                stationarySince = now
            }
            if trigger.opens(point, on: allowed ? screen?.frame : nil, now: now, right: model.modes.right), let screen {
                show(on: screen, manual: false)
            } else if !pressed && now - stationarySince > 0.5 {
                waitForMovement()
            }
            return
        }
        if trigger.closes(
            point, panel: panel.frame,
            busy: (model.busy && !model.waitingForFile) || !trackingMenus.isEmpty || now < grace, now: now)
        {
            dismiss()
        } else if now - lastPlayback >= 0.8 {
            lastPlayback = now
            model.updatePlayback()
        }
    }
}

@main struct Main {
    @MainActor static func main() {
        let system = NSApplication.shared
        system.setActivationPolicy(.accessory)
        let app = App()
        system.delegate = app
        withExtendedLifetime(app) { system.run() }
    }
}

import AppKit
import EventKit
import SwiftUI

@MainActor final class Model: ObservableObject {
    static let storageKey = "shelf.v1"
    let defaults: UserDefaults
    var languageChanged: () -> Void = {}
    @Published var language: AppLanguage {
        didSet {
            guard oldValue != language else { return }
            defaults.set(language.rawValue, forKey: AppLanguage.key)
            Localization.shared.select(language)
            message = ""
            lastRefresh = .distantPast
            if visible && settings == nil && active(.calendar) { refresh(force: true) }
            languageChanged()
        }
    }
    @Published var drawer: Drawer? {
        didSet {
            if drawer != .tray { waitingForFile = false }
            typing = false
            if drawer == nil && oldValue != nil { refreshBoard() } else if drawer != nil { stopMedia() }
        }
    }
    @Published var nowEnabled: Bool { didSet { defaults.set(nowEnabled, forKey: "now.enabled") } }
    @Published var skipped = Set<NowAction>()
    @Published var workspace: Workspace { didSet { defaults.writeJSON(workspace, forKey: Workspace.key) } }
    @Published var expandedTasks = false
    @Published var waitingForFile = false
    @Published var tray = Tray()
    @Published var pocketDraft = ""
    @Published var processing = false
    var updateHotkey: (PanelAction, Bool) -> Bool = { _, _ in false }
    @Published var activeKeys = Set<PanelAction>()
    @Published var unavailableKeys = Set<PanelAction>()
    @Published var modes: Modes {
        didSet { defaults.writeJSON(modes, forKey: Modes.key) }
    }
    @Published var runningCommand: String?
    @Published var commandResult: String?
    @Published var artifact: URL?
    var checkingFile = false
    var artifactDate: Date?
    @Published var artifactChanged = false
    var since = Date()
    @Published var privacy = false {
        didSet {
            drawer = nil
            settings = nil
            editing = false
            message = ""
            typing = false
            defaults.set(privacy, forKey: "privacy")
            clips.start(!privacy && shows(.clipboard))
            if privacy { stopMedia() } else { refreshBoard() }
        }
    }
    let alerts = TaskAlerts()
    let tools: ToolStore
    let clips: ClipStore
    @Published var page = 0 { didSet { if oldValue != page { refreshBoard() } } }
    @Published var board: Board {
        didSet {
            guard oldValue != board else { return }
            if oldValue.mini != board.mini { typing = false }
            defaults.writeJSON(board, forKey: Board.key)
            refreshBoard()
        }
    }
    @Published var hour = Calendar.current.component(.hour, from: Date())
    @Published var highlightedTask: UUID?
    @Published var highlightedResource: SectionID?
    @Published var shelf: Shelf {
        didSet {
            defaults.writeJSON(shelf, forKey: Self.storageKey)
            if oldValue.folders != shelf.folders {
                if let path = workspace.selected, !shelf.folders.contains(path) { workspace.select(nil) }
                tools.migrateLinks(folders: shelf.folders)
            }
            if oldValue.tasks != shelf.tasks {
                alerts.sync(shelf.tasks, ask: !TaskAlert.upcoming(shelf.tasks, now: Date()).isEmpty)
            }
        }
    }
    let limits = LimitStore()
    @Published var fx: Effects {
        didSet {
            defaults.writeJSON(fx, forKey: Effects.key)
        }
    }
    private var seeking = false
    func seek(_ info: MediaInfo, fraction: Double) {
        guard fx.seek, !seeking, media?.identity == info.identity, info.canSeek else { return }
        seeking = true
        Task {
            let ok = await Task.detached { MediaStream.seek(info, fraction: fraction) }.value
            seeking = false
            if !ok && visible && media?.identity == info.identity {
                message = tr("Плеер не принял перемотку")
            }
        }
    }
    @Published var presentation = 0
    @Published var visible = false
    @Published var settings: StyleTab? {
        didSet {
            guard visible else { return }
            if settings == nil {
                refreshBoard()
            } else if oldValue == nil {
                stopMedia()
            }
        }
    }
    @Published var appearance: Appearance {
        didSet {
            guard appearance != oldValue else { return }
            appearance.save(defaults)
            if appearance.panel.shows(.clipboard) != oldValue.panel.shows(.clipboard) {
                clips.start(!privacy && shows(.clipboard))
            }
            if !active(.player) { stopMedia() }
            if !shows(.metrics) && oldValue.panel.shows(.metrics) {
                sampled = Stats()
                diskRead = .distantPast
            }
        }
    }
    func shows(_ block: SectionID) -> Bool { appearance.panel.shows(block) }
    func customize(_ tab: StyleTab) {
        editing = false
        typing = false
        scheduling = nil
        drawer = nil
        settings = tab
    }
    let metrics = Metrics()
    private var diskRead = Date.distantPast
    private var icons = NSCache<NSString, NSImage>()
    func icon(_ path: String) -> NSImage {
        let key = path as NSString
        if let icon = icons.object(forKey: key) { return icon }
        let icon = NSWorkspace.shared.icon(forFile: path)
        icons.setObject(icon, forKey: key)
        return icon
    }
    private var sampled = Stats()
    @Published var playback = Playback()
    @Published private(set) var media: MediaInfo?
    let stream = MediaStream()
    var fit: (CGFloat, CGFloat) -> Void = { _, _ in }
    func startMedia() {
        guard boardVisible, active(.player) else { return }
        stream.start(artwork: fx.wantsArt) { [weak self] update in
            guard let self else { return }
            if self.media != update { self.media = update }
        }
    }

    func stopMedia() {
        stream.stop()
        media = nil
    }

    func playerPath(_ bundle: String) -> String? {
        playerIDs.first(where: { Playback.matches(bundle, $0.value) })?.key
    }

    private lazy var playerIDs = Dictionary(
        uniqueKeysWithValues: players.compactMap { path in
            Bundle(path: path)?.bundleIdentifier.map { (path, $0) }
        })
    private var checkingPlayback = false
    func updatePlayback() {
        guard boardVisible, active(.player), !checkingPlayback else { return }
        checkingPlayback = true
        let players = playerIDs
        DispatchQueue.global(qos: .utility).async { [self] in
            let result = Playback.read(players: players)
            DispatchQueue.main.async { [weak self] in
                self?.checkingPlayback = false
                if self?.playback != result { self?.playback = result }
            }
        }
    }

    func sample() {
        guard shows(.metrics) else { return }
        sampled.sample(time: Date.timeIntervalSinceReferenceDate)
    }
    @Published var editing = false
    @Published var typing = false
    @Published var draft = ""
    @Published var draftDue: Deadline?
    @Published var scheduling: UUID?
    let draftID = UUID()
    @Published var draftReminder: Reminder?

    func setDeadline(id: UUID, due: Deadline?, reminder: Reminder?) {
        if id == draftID {
            draftDue = due
            draftReminder = reminder
        } else if let index = shelf.tasks.firstIndex(where: { $0.id == id }) {
            var task = shelf.tasks[index]
            task.due = due
            task.reminder = reminder
            if due == nil { task.details.cycle = .never }
            shelf.tasks[index] = task
        }
    }
    @Published var message = ""
    @Published var agenda = [AgendaRow]()
    @Published var connected = false
    @Published var calendarLabel = "Подключить календарь"
    var modal = false
    var hide: () -> Void = {}
    var busy: Bool { drawer != nil || modal || typing || editing || settings != nil || scheduling != nil }
    private let events = EKEventStore()
    private var lastRefresh = Date.distantPast
    let players = ["/Applications/Helium.app", "/Applications/Spotify.app", "/Applications/Яндекс Музыка.app"]
        .filter { FileManager.default.fileExists(atPath: $0) }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        privacy = defaults.bool(forKey: "privacy")
        modes = defaults.readJSON(Modes.self, forKey: Modes.key) ?? Modes()
        workspace = defaults.readJSON(Workspace.self, forKey: Workspace.key) ?? Workspace()
        nowEnabled = defaults.object(forKey: "now.enabled") as? Bool ?? true
        let choice = AppLanguage.load(defaults)
        language = choice
        Localization.shared.select(choice)
        self.board = Board.load(defaults)
        self.tools = ToolStore(defaults: defaults)
        self.clips = ClipStore(defaults: defaults)
        appearance = Appearance.load(defaults)
        fx = Effects.load(defaults)
        icons.countLimit = 48
        shelf = defaults.readJSON(Shelf.self, forKey: Self.storageKey) ?? Shelf.initial()
        if let path = workspace.selected, !shelf.folders.contains(path) { workspace.select(nil) }
        tools.migrateLinks(folders: shelf.folders)
    }

    func select(app: Bool) {
        modal = true
        defer { modal = false }
        let chooser = NSOpenPanel()
        chooser.title = app ? tr("Выбери приложения") : tr("Выбери папки проектов")
        chooser.prompt = tr("Добавить")
        chooser.canChooseFiles = app
        chooser.canChooseDirectories = !app
        chooser.allowsMultipleSelection = true
        chooser.canCreateDirectories = false
        if app { chooser.allowedContentTypes = [.applicationBundle] }
        chooser.directoryURL =
            app ? URL(fileURLWithPath: "/Applications") : FileManager.default.homeDirectoryForCurrentUser
        NSApp.activate()
        guard chooser.runModal() == .OK else { return }
        for url in chooser.urls {
            if app {
                if !shelf.apps.contains(url.path) { shelf.apps.append(url.path) }
            } else if !shelf.folders.contains(url.path) {
                shelf.folders.append(url.path)
            }
        }
    }

    func open(_ path: String, editor: Bool = false) {
        message = ""
        guard FileManager.default.fileExists(atPath: path) else {
            message = tr("Не найдено — ") + Shelf.label(path)
            return
        }
        let url = URL(fileURLWithPath: path)
        if editor {
            NSWorkspace.shared.open(
                [url], withApplicationAt: URL(fileURLWithPath: "/Applications/Cursor.app"),
                configuration: .init()
            ) { [weak self] _, error in
                DispatchQueue.main.async {
                    if error == nil { self?.hide() } else { self?.message = tr("Не удалось открыть в Cursor") }
                }
            }
        } else if NSWorkspace.shared.open(url) {
            hide()
        } else {
            message = tr("Не удалось открыть ") + Shelf.label(path)
        }
    }

    @Published var accessNotice = false
    static func accessibilitySettings() {
        if let link = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(link)
        }
    }

    func send(_ key: MediaKey) {
        message = ""
        accessNotice = false
        if media != nil && stream.running, let path = MediaControl.executable() {
            let child = Process()
            child.executableURL = URL(fileURLWithPath: path)
            child.arguments = [key.command]
            child.standardError = FileHandle.nullDevice
            child.standardOutput = FileHandle.nullDevice
            child.terminationHandler = { [weak self] proc in
                if proc.terminationStatus != 0 {
                    DispatchQueue.main.async {
                        if self?.visible == true { self?.message = tr("Плеер отклонил команду") }
                    }
                }
            }
            do {
                try child.run()
                return
            } catch {
                // Fall back to system media keys.
            }
        }
        if !CGPreflightPostEventAccess() {
            accessNotice = true
            _ = CGRequestPostEventAccess()
            Self.accessibilitySettings()
            return
        }
        guard let down = key.event(down: true), let up = key.event(down: false) else {
            message = tr("Не удалось отправить медиаклавишу")
            return
        }
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }

    func calendarTapped() {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: open("/System/Applications/Calendar.app")
        case .notDetermined, .writeOnly:
            modal = true
            events.requestFullAccessToEvents { [weak self] _, _ in
                DispatchQueue.main.async {
                    self?.modal = false
                    self?.lastRefresh = .distantPast
                    self?.refresh(force: true)
                }
            }
        default:
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
                NSWorkspace.shared.open(url)
            }
        }
    }

    func refresh(force: Bool = false) {
        let now = Date()
        guard !privacy, drawer == nil, modes.focus == nil, settings == nil || settings == .effects else { return }
        if boardVisible {
            let projectNeedsLimits = nowEnabled && workspace.selected != nil && shows(.limits)
            if active(.limits) || projectNeedsLimits { limits.refresh() }
        }
        if shows(.metrics) {
            if now.timeIntervalSince(diskRead) >= 15 {
                sampled.updateDisk()
                diskRead = now
            }
            sampled.battery = fx.battery ? Battery.current() : nil
            metrics.value = sampled
        }
        guard settings == nil && (active(.calendar) || (nowEnabled && shows(.calendar))) else { return }
        #if !QA
            guard now.timeIntervalSince(lastRefresh) > (force ? 5 : 45) else { return }
            lastRefresh = now
            let status = EKEventStore.authorizationStatus(for: .event)
            connected = status == .fullAccess
            guard connected else {
                agenda = []
                calendarLabel = status == .denied || status == .restricted ? "Настроить доступ" : "Подключить календарь"
                return
            }
            calendarLabel = "Сегодня"
            let end = Calendar.current.dateInterval(of: .day, for: now)!.end
            let predicate = events.predicateForEvents(withStart: now, end: end, calendars: nil)
            let list = events.events(matching: predicate).filter { $0.status != .canceled && $0.endDate > now }
                .sorted { $0.startDate < $1.startDate }
            let fmt = DateFormatter()
            fmt.dateFormat = "HH:mm"
            let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
            agenda = list.prefix(12).map { event in
                let time: String
                if event.isAllDay {
                    time = tr("Весь день")
                } else if event.startDate < now {
                    time = tr("Сейчас")
                } else {
                    time = fmt.string(from: event.startDate)
                }
                let text = [event.url?.absoluteString, event.location, event.notes].compactMap { $0 }.joined(
                    separator: " ")
                let join = detector?.matches(in: text, range: NSRange(text.startIndex..., in: text))
                    .compactMap { $0.url.flatMap { AgendaRow.meetingURL($0.absoluteString) } }.first
                return AgendaRow(
                    time: time, title: event.title ?? tr("Событие"), start: event.isAllDay ? nil : event.startDate,
                    end: event.endDate, join: join)
            }
        #endif
    }
}

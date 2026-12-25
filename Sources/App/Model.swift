import AppKit
import EventKit
import SwiftUI
import IOKit.hidsystem

struct Stats {
    var battery: Battery?
    var cpu: Int?
    var ram: Double?
    var free: Int?
    var availableRatio: Double?
    var history = UsageHistory()
    private var last: [UInt32]?

    mutating func sample(time: TimeInterval) {
        cpu = nil
        ram = nil
        var info = host_cpu_load_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: info) / 4)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        let ok = withUnsafeMutablePointer(to: &info) { p in
            p.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        if ok == KERN_SUCCESS {
            let t = info.cpu_ticks
            let current = [t.0, t.1, t.2, t.3]
            if let last {
                let d = zip(current, last).map { Double($0 &- $1) }
                let total = d.reduce(0,+)
                if total > 0 { cpu = Int((100 * (1 - d[Int(CPU_STATE_IDLE)] / total)).rounded()) }
            }
            last = current
        }
        var vm = vm_statistics64_data_t()
        var size = mach_msg_type_number_t(MemoryLayout.size(ofValue: vm) / 4)
        let result = withUnsafeMutablePointer(to: &vm) { p in
            p.withMemoryRebound(to: integer_t.self, capacity: Int(size)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &size)
            }
        }
        if result == KERN_SUCCESS {
            let pages = Double(vm.active_count) + Double(vm.wire_count) + Double(vm.compressor_page_count)
            ram = pages * Double(vm_kernel_page_size) / 1073741824
        }
        if let cpu, let ram {
            history.append(time: time, cpu: Double(cpu), ram: ram)
        }
    }

    mutating func updateDisk() {
        if let volume = try? FileManager.default.homeDirectoryForCurrentUser
            .resourceValues(forKeys: [.volumeAvailableCapacityKey, .volumeTotalCapacityKey]),
           let bytes = volume.volumeAvailableCapacity, let total = volume.volumeTotalCapacity, total > 0 {
            free = bytes / 1073741824
            availableRatio = min(1, max(0, Double(bytes) / Double(total)))
        }
    }
}

enum MediaKey: CaseIterable {
    case previous, play, next
    var code: Int {
        switch self {
        case .previous: return Int(NX_KEYTYPE_PREVIOUS)
        case .play: return Int(NX_KEYTYPE_PLAY)
        case .next: return Int(NX_KEYTYPE_NEXT)
        }
    }
    func event(down: Bool) -> CGEvent? {
        let flags = (down ? 0xA : 0xB) << 8
        return NSEvent.otherEvent(with: .systemDefined, location: .zero,
            modifierFlags: .init(rawValue: UInt(flags)), timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: 0, context: nil, subtype: 8, data1: (code << 16) | flags, data2: -1)?.cgEvent
    }
}

@MainActor final class Metrics: ObservableObject {
    @Published var value = Stats()
}

@MainActor final class Model: ObservableObject {
    static let storageKey = "shelf.v1"
    let defaults: UserDefaults
    let alerts = TaskAlerts()
    let tools: ToolStore
    let clips: ClipStore
    @Published var page = 0 { didSet { if oldValue != page { refreshBoard() } } }
    @Published var board: Board {
        didSet {
            guard oldValue != board else { return }
            if oldValue.mini != board.mini { typing = false }
            if let bytes = try? JSONEncoder().encode(board) { defaults.set(bytes,forKey:Board.key) }
            refreshBoard()
        }
    }
    @Published var hour = Calendar.current.component(.hour, from: Date())
    @Published var highlightedTask: UUID?
    @Published var highlightedResource: SectionID?
    @Published var shelf: Shelf {
        didSet {
            if let data = try? JSONEncoder().encode(shelf) { defaults.set(data, forKey: Self.storageKey) }
            if oldValue.tasks != shelf.tasks {
                alerts.sync(shelf.tasks, ask: !TaskAlert.upcoming(shelf.tasks, now: Date()).isEmpty)
            }
        }
    }
    let limits = LimitStore()
    @Published var fx: Effects {
        didSet {
            if let data = try? JSONEncoder().encode(fx) { defaults.set(data, forKey: Effects.key) }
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
                message = "Плеер не принял перемотку"
            }
        }
    }
    @Published var visible = false
    @Published var settings: StyleTab? {
        didSet {
            guard visible else { return }
            if settings == nil {
                refreshBoard()
            } else if oldValue == nil { stopMedia() }
        }
    }
    @Published var appearance: Appearance {
        didSet {
            guard appearance != oldValue else { return }
            appearance.save(defaults)
            if appearance.panel.shows(.clipboard) != oldValue.panel.shows(.clipboard) { clips.start(shows(.clipboard)) }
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
        settings = tab
    }
    let metrics = Metrics()
    var stats: Stats { metrics.value }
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
        guard visible, settings == nil, active(.player) else { return }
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

    private lazy var playerIDs = Dictionary(uniqueKeysWithValues: players.compactMap { path in
        Bundle(path: path)?.bundleIdentifier.map { (path, $0) }
    })
    private var checkingPlayback = false
    func updatePlayback() {
        guard visible, settings == nil, active(.player), !checkingPlayback else { return }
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
    var busy: Bool { modal || typing || editing || settings != nil || scheduling != nil }
    private let events = EKEventStore()
    private var lastRefresh = Date.distantPast
    let players = ["/Applications/Helium.app", "/Applications/Spotify.app", "/Applications/Яндекс Музыка.app"]
        .filter { FileManager.default.fileExists(atPath: $0) }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.board = Board.load(defaults)
        self.tools = ToolStore(defaults:defaults)
        self.clips = ClipStore(defaults:defaults)
        appearance = Appearance.load(defaults)
        fx = Effects.load(defaults)
        icons.countLimit = 48
        shelf = defaults.data(forKey: Self.storageKey).flatMap {
            try? JSONDecoder().decode(Shelf.self, from: $0)
        } ?? Shelf.initial()
    }

    func select(app: Bool) {
        modal = true
        defer { modal = false }
        let chooser = NSOpenPanel()
        chooser.title = app ? "Выбери приложения" : "Выбери папки проектов"
        chooser.prompt = "Добавить"
        chooser.canChooseFiles = app
        chooser.canChooseDirectories = !app
        chooser.allowsMultipleSelection = true
        chooser.canCreateDirectories = false
        if app { chooser.allowedContentTypes = [.applicationBundle] }
        chooser.directoryURL = app ? URL(fileURLWithPath: "/Applications") : FileManager.default.homeDirectoryForCurrentUser
        NSApp.activate()
        guard chooser.runModal() == .OK else { return }
        for url in chooser.urls {
            if app {
                if !shelf.apps.contains(url.path) { shelf.apps.append(url.path) }
            } else if !shelf.folders.contains(url.path) { shelf.folders.append(url.path) }
        }
    }

    func open(_ path: String, editor: Bool = false) {
        message = ""
        guard FileManager.default.fileExists(atPath: path) else {
            message = "Не найдено — " + Shelf.label(path)
            return
        }
        let url = URL(fileURLWithPath: path)
        if editor {
            NSWorkspace.shared.open([url], withApplicationAt: URL(fileURLWithPath: "/Applications/Cursor.app"),
                                    configuration: .init()) { [weak self] _, error in
                DispatchQueue.main.async {
                    if error == nil { self?.hide() } else { self?.message = "Не удалось открыть в Cursor" }
                }
            }
        } else if NSWorkspace.shared.open(url) { hide() }
        else { message = "Не удалось открыть " + Shelf.label(path) }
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
        if media != nil && stream.running {
            let command = key == .play ? "toggle-play-pause" : key == .next ? "next-track" : "previous-track"
            let child = Process()
            child.executableURL = URL(fileURLWithPath: "/opt/homebrew/bin/media-control")
            child.arguments = [command]
            child.standardError = FileHandle.nullDevice
            child.standardOutput = FileHandle.nullDevice
            child.terminationHandler = { [weak self] proc in
                if proc.terminationStatus != 0 {
                    DispatchQueue.main.async {
                        if self?.visible == true { self?.message = "Плеер отклонил команду" }
                    }
                }
            }
            do { try child.run(); return } catch { /* системные медиаклавиши */ }
        }
        if !CGPreflightPostEventAccess() {
            accessNotice = true
            _ = CGRequestPostEventAccess()
            Self.accessibilitySettings()
            return
        }
        guard let down = key.event(down: true), let up = key.event(down: false) else {
            message = "Не удалось отправить медиаклавишу"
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
                DispatchQueue.main.async { self?.modal = false; self?.lastRefresh = .distantPast; self?.refresh(force: true) }
            }
        default:
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
                NSWorkspace.shared.open(url)
            }
        }
    }

    func refresh(force: Bool = false) {
        let now = Date()
        guard settings == nil || settings == .effects else { return }
        if active(.limits) && visible && settings == nil { limits.refresh() }
        if shows(.metrics), now.timeIntervalSince(diskRead) >= 15 {
            sampled.updateDisk()
            diskRead = now
        }
        if shows(.metrics) {
            sampled.battery = fx.battery ? Battery.current() : nil
            metrics.value = sampled
        }
        guard settings == nil && active(.calendar) else { return }
        #if QA
        return
        #else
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
        agenda = list.prefix(6).map {
            let time = $0.isAllDay ? "Весь день" : ($0.startDate < now ? "Сейчас" : fmt.string(from: $0.startDate))
            return AgendaRow(time: time, title: $0.title ?? "Событие")
        }
        #endif
    }
}

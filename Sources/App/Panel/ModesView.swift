import SwiftUI

extension Model {
    func applyProfile(_ next: LayoutPreset) {
        guard next != modes.profile else { return }
        let current = LayoutSnapshot(board: board, hidden: appearance.panel.hidden, now: nowEnabled)
        let layout = modes.switchTo(next, current: current)
        appearance.panel.hidden = layout.hidden
        nowEnabled = layout.now
        board = layout.board
        drawer = nil
        highlightedTask = nil
        highlightedResource = nil
        page = 0
        refreshBoard()
    }
    func runShortcut() {
        let name = modes.shortcut.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, runningCommand == nil else { return }
        let child = Process()
        child.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
        child.arguments = ["run", name]
        child.standardInput = FileHandle.nullDevice
        child.standardOutput = FileHandle.nullDevice
        child.standardError = FileHandle.nullDevice
        child.terminationHandler = { [weak self] job in
            let ok = job.terminationReason == .exit && job.terminationStatus == 0
            Task { @MainActor in
                self?.runningCommand = nil
                self?.commandResult = (ok ? tr("Готово") : tr("Ошибка команды")) + " · " + name
            }
        }
        do {
            try child.run()
            runningCommand = name
            commandResult = nil
        } catch { message = error.localizedDescription }
    }
    func startFocus(_ id: UUID?, minutes: Int = 25) {
        modes.focus = FocusSession(task: id, end: Date().addingTimeInterval(Double(minutes * 60)))
        drawer = nil
        page = 0
        stopMedia()
    }
    var focusTask: Todo? { shelf.tasks.first { $0.id == modes.focus?.task } }
    func checkArtifact() {
        guard let file = artifact, !checkingFile, !artifactChanged else { return }
        checkingFile = true
        Task {
            defer { checkingFile = false }
            let date = await Task.detached(priority: .utility) {
                try? URL(fileURLWithPath: file.path).resourceValues(forKeys: [.contentModificationDateKey])
                    .contentModificationDate
            }.value
            guard artifact == file, let date else { return }
            if let baseline = artifactDate, baseline != date { artifactChanged = true }
            artifactDate = date
        }
    }
    func pickArtifact() {
        modal = true
        defer { modal = false }
        let picker = NSOpenPanel()
        picker.canChooseDirectories = true
        picker.title = tr("Выбери результат сборки")
        if picker.runModal() == .OK, let url = picker.url {
            artifact = url
            artifactDate = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            artifactChanged = false
        }
    }
}
struct FocusView: View {
    @ObservedObject var m: Model
    var body: some View {
        if let session = m.modes.focus {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                VStack(spacing: 10) {
                    Label(tr("Фокус"), systemImage: "scope").font(.headline)
                    if let task = m.focusTask { Text(verbatim: task.title).lineLimit(3) }
                    if context.date < session.end {
                        Text(session.end, style: .timer).font(.system(size: 28, weight: .medium)).monospacedDigit()
                            .foregroundStyle(m.appearance.panel.accent.color)
                    } else {
                        Text(tr("Время вышло")).font(.title3)
                    }
                    HStack {
                        Button(tr("Выйти из фокуса")) {
                            m.modes.focus = nil
                            m.refreshBoard()
                        }
                        if let task = m.focusTask, !task.done {
                            Button(tr("Выполнить")) {
                                if let i = m.shelf.tasks.firstIndex(where: { $0.id == task.id }) {
                                    m.shelf.tasks[i].complete()
                                }
                                m.modes.focus = nil
                                m.refreshBoard()
                            }
                        }
                    }.buttonStyle(.bordered)
                }.frame(maxWidth: .infinity).panelCard()
            }
        }
    }
}

struct ModesView: View {
    @State private var showKeys = false
    @ObservedObject var m: Model
    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            Picker(tr("Профиль"), selection: Binding(get: { m.modes.profile }, set: m.applyProfile)) {
                ForEach(LayoutPreset.allCases, id: \.self) { Text(tr($0.rawValue)).tag($0) }
            }
            Toggle(tr("Карточка «Сейчас»"), isOn: $m.nowEnabled)
            Divider()
            Picker(tr("Край"), selection: $m.modes.right) {
                Text(tr("Слева")).tag(false)
                Text(tr("Справа")).tag(true)
            }.pickerStyle(.segmented)
            Picker(tr("Монитор"), selection: $m.modes.screen) {
                Text(tr("Под курсором")).tag(nil as String?)
                ForEach(NSScreen.screens, id: \.displayKey) { screen in
                    Text(screen.localizedName).tag(Optional(screen.displayKey))
                }
            }
            DisclosureGroup(tr("Горячие клавиши"), isExpanded: $showKeys) {
                ForEach(PanelAction.allCases, id: \.self) { command in
                    Toggle(
                        isOn: Binding(
                            get: { m.activeKeys.contains(command) },
                            set: { m.setShortcut(command, enabled: $0) })
                    ) {
                        HStack {
                            Text(command.title)
                            Spacer()
                            Text(command.keys).monospaced().foregroundStyle(.secondary)
                        }
                    }.padding(.top, 5)
                    if m.unavailableKeys.contains(command) {
                        Text(tr("Сочетание клавиш занято")).font(.caption).foregroundStyle(.orange)
                    }
                }
            }.onAppear { showKeys = !m.unavailableKeys.isEmpty }
            Divider()
            Text(tr("Быстрая команда Apple")).font(.headline)
            HStack {
                TextField(tr("Имя команды"), text: $m.modes.shortcut).textFieldStyle(.roundedBorder)
                    .onChange(of: m.modes.shortcut) { _, _ in m.modes.runOnResume = false }
                Button(tr("Запустить")) { m.runShortcut() }.disabled(
                    m.modes.shortcut.isEmpty || m.runningCommand != nil)
            }
            if let name = m.runningCommand { Label(name, systemImage: "hourglass").font(.caption) }
            if let result = m.commandResult {
                Button {
                    m.commandResult = nil
                } label: {
                    Label(result, systemImage: "xmark.circle")
                }.font(.caption)
            }
            Toggle(tr("Запускать при продолжении проекта"), isOn: $m.modes.runOnResume).disabled(
                m.modes.shortcut.isEmpty)
            Divider()
            Text(tr("Результат сборки")).font(.headline)
            Text(tr("Следить за изменением выбранного файла до выхода из Кромки.")).font(.caption).foregroundStyle(
                .secondary)
            if let url = m.artifact {
                HStack {
                    Button(url.lastPathComponent) {
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                        m.artifactChanged = false
                        m.artifactDate = nil
                    }.lineLimit(1)
                    Spacer()
                    Button {
                        m.artifact = nil
                        m.artifactChanged = false
                    } label: {
                        Image(systemName: "xmark.circle")
                    }
                }
            }
            Button(tr("Выбери результат сборки")) { m.pickArtifact() }
        }.toggleStyle(.checkbox).controlSize(.small)
    }
}
struct ActivityView: View {
    @ObservedObject var tools: ToolStore
    let since: Date
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            if tools.history.events.isEmpty { Text(tr("Подтверждённых сбоев пока нет")).foregroundStyle(.secondary) }
            ForEach(tools.history.events) { event in
                HStack {
                    Image(systemName: event.down ? "exclamationmark.triangle" : "checkmark.circle").foregroundStyle(
                        event.down ? Color.orange : .green)
                    VStack(alignment: .leading) {
                        Text(ResourceCheck.name(event.key)).lineLimit(1).truncationMode(.middle)
                        HStack {
                            Text(event.time, format: .dateTime.day().month().hour().minute())
                            if let start = event.since {
                                Text(
                                    "· "
                                        + Duration.seconds(max(0, event.time.timeIntervalSince(start))).formatted(
                                            .time(pattern: .hourMinuteSecond)))
                            }
                            if event.time > since { Text(tr("Новое")) }
                        }.font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}

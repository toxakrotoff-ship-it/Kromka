import AppKit
import SwiftUI
import UniformTypeIdentifiers

private let faint = Color.white.opacity(0.07)

private struct Hover: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(Highlight(pressed: configuration.isPressed))
    }
}

private struct Highlight: ViewModifier {
    @State private var over = false
    let pressed: Bool
    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            .background(.white.opacity(over ? 0.12 : 0), in: RoundedRectangle(cornerRadius: 10))
            .scaleEffect(pressed ? 0.98 : 1)
            .onHover { over = $0 }
    }
}

private let glint = LinearGradient(
    colors: [.white.opacity(0.42), .white.opacity(0.09), .white.opacity(0.04), .white.opacity(0.20)],
    startPoint: .topLeading, endPoint: .bottomTrailing)

struct Dashboard: View {
    @ObservedObject var m: Model
    @State private var dropping = false
    @FocusState private var focus: Bool
    @FocusState private var clockFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduce
    private var animate: Bool { m.visible && !reduce }
    private var mint: Color { m.appearance.panel.accent.color }

    private func tool(_ icon: String, _ hint: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 14, weight: .medium))
                .frame(width: 30, height: 30)
        }.help(hint).accessibilityLabel(hint)
    }
    private func badge(_ path: String, size: CGFloat) -> some View {
        Image(nsImage: m.icon(path))
            .resizable().interpolation(.high).frame(width: size, height: size)
            .modifier(Magnify(enabled: animate && m.fx.zoom && !m.editing))
    }
    private var header: some View {
        HStack(spacing: 6) {
            Button {
                guard !m.privacy else { return }
                focus = false
                if m.settings == .clock { m.settings = nil } else { m.customize(.clock) }
            } label: {
                ClockDisplay(style: m.appearance.clock, visible: m.visible, flip: animate && m.fx.digits)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(minHeight: 36)
            }.focused($clockFocused).focusEffectDisabled()
                .overlay {
                    if clockFocused {
                        RoundedRectangle(cornerRadius: 9).stroke(mint.opacity(0.5), lineWidth: 1).allowsHitTesting(
                            false)
                    }
                }
                .help(tr("Настроить часы и оформление"))
            if m.privacy {
                tool("eye.slash", tr("Выйти из приватного режима")) { m.privacy = false }
                tool("xmark", tr("Скрыть панель")) { m.hide() }
            } else if m.modes.focus != nil && m.settings == nil && m.drawer == nil {
                tool("xmark", tr("Скрыть панель")) { m.hide() }
            } else if m.drawer != nil {
                tool("chevron.backward", tr("Вернуться")) { m.drawer = nil }
                tool("xmark", tr("Скрыть панель")) { m.hide() }
            } else if m.settings != nil {
                Button {
                    m.settings = nil
                } label: {
                    Text(tr("Готово")).fontWeight(.semibold).foregroundStyle(.black.opacity(0.86))
                        .padding(.horizontal, 10).frame(height: 30)
                        .background(mint, in: Capsule())
                }.clipShape(Capsule())
            } else {
                tool(
                    m.editing ? "checkmark.circle.fill" : "slider.horizontal.3",
                    m.editing ? tr("Готово") : (m.board.mini || m.page == 1 ? tr("Виджеты") : tr("Изменить ярлыки"))
                ) {
                    focus = false
                    if !m.editing && (m.board.mini || m.page == 1) {
                        m.customize(.panel)
                    } else {
                        m.editing.toggle()
                        m.refreshBoard()
                    }
                }.foregroundStyle(m.editing ? mint : Color.white)
                if !m.editing { ActionMenu(m: m) }
                tool("xmark", tr("Скрыть панель")) { m.hide() }.foregroundStyle(.secondary)
            }
        }
    }
    private func shortcuts(_ key: SectionID) -> some View {
        VStack(spacing: 10) {
            if m.editing && key == .apps {
                Text(tr("Минус убирает только ярлык")).foregroundStyle(mint)
            }
            if key == .apps {
                LazyVGrid(
                    columns: Array(
                        repeating: GridItem(.flexible(), spacing: 3), count: m.board.size(.apps).pick(7, 6, 5)),
                    spacing: 4
                ) {
                    ForEach(m.shelf.apps, id: \.self) { path in
                        Button {
                            if m.editing { m.shelf.apps.removeAll { $0 == path } } else { m.open(path) }
                        } label: {
                            badge(path, size: m.board.size(.apps).pick(34, 43, 51)).overlay(alignment: .topTrailing) {
                                if m.editing {
                                    Image(systemName: "minus.circle.fill").symbolRenderingMode(.palette)
                                        .foregroundStyle(.white, .red)
                                }
                            }
                        }.help(URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent)
                    }
                    if m.editing || m.shelf.apps.isEmpty {
                        tool("plus", tr("Добавить приложения")) { m.select(app: true) }
                    }
                }
            }
            if key == .folders {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                    ForEach(
                        m.shelf.folders.prefix(
                            m.editing ? m.shelf.folders.count : m.board.size(.folders).pick(2, 4, 8)), id: \.self
                    ) { path in
                        Button {
                            if m.editing {
                                m.shelf.folders.removeAll { $0 == path }
                            } else {
                                m.open(path, editor: NSEvent.modifierFlags.contains(.option))
                            }
                        } label: {
                            HStack(spacing: 7) {
                                Image(systemName: m.editing ? "minus.circle.fill" : "folder.fill")
                                    .foregroundStyle(m.editing ? .red : Color(red: 0.53, green: 0.80, blue: 1))
                                Text(Shelf.label(path)).font(.system(size: 13, weight: .medium)).lineLimit(1)
                                Spacer(minLength: 0)
                            }.padding(.horizontal, 10).frame(height: m.board.size(.folders).pick(27, 34, 42))
                                .background(faint, in: RoundedRectangle(cornerRadius: 10))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10).strokeBorder(
                                        .white.opacity(0.10), lineWidth: 0.6))
                        }.help(m.editing ? tr("Убрать ярлык") : path + tr("\n⌥ + клик открывает в Cursor"))
                            .contextMenu { Button(tr("Выбрать проект")) { m.choose(path) } }
                    }
                    if !m.editing && m.shelf.folders.count > m.board.size(.folders).pick(2, 4, 8) {
                        Button(tr("Все проекты")) { m.drawer = .projects }.foregroundStyle(mint)
                    }
                    if m.editing || m.shelf.folders.isEmpty {
                        Button {
                            m.select(app: false)
                        } label: {
                            Label(tr("Добавить"), systemImage: "plus").frame(maxWidth: .infinity).frame(height: 34)
                        }.foregroundStyle(mint)
                    }
                }
            }
        }
    }
    private func mediaButton(_ symbol: String, _ title: String, key: MediaKey) -> some View {
        let main = key == .play
        return Button {
            m.send(key)
        } label: {
            Image(systemName: symbol)
                .font(.system(size: main ? 15 : 14, weight: .semibold))
                .foregroundStyle(main ? Color.black : Color.white)
                .offset(x: symbol == "play.fill" ? 1 : 0)
                .frame(width: 34, height: 34)
                .background(main ? mint : Color.clear, in: Circle())
        }
        .clipShape(Circle()).contentShape(Circle()).help(title).accessibilityLabel(title)
    }

    private var music: some View {
        let scale = m.board.size(.player)
        let state = m.playback
        let info = m.media
        let source = info.flatMap { m.playerPath($0.bundle) }
        let active = info?.playing ?? !state.playing.isEmpty
        let fallback = m.players.first { state.playing.contains($0) } ?? m.players.first { state.output.contains($0) }
        let path = info == nil ? fallback : source
        let name = path.map { URL(fileURLWithPath: $0).deletingPathExtension().lastPathComponent }
        let video = path.map { state.video.contains($0) } ?? false
        let status =
            info?.playing == false ? tr("Пауза") : video ? tr("Видео") : active ? tr("Играет") : tr("Аудиовыход")
        let details = [name, info?.artist, name == nil && info == nil ? nil : status].compactMap { $0 }.filter {
            !$0.isEmpty
        }.joined(separator: "  ·  ")
        let accent = active ? mint : mint.opacity(0.75)
        let art = info?.art
        let change = animate && m.fx.dissolve
        let artworkID = art?.key ?? 0
        return VStack(alignment: .leading, spacing: 7) {
            if info != nil || !details.isEmpty {
                HStack(spacing: 10) {
                    if scale != .small, m.fx.cover, let art {
                        art.cover.scaledToFill().frame(
                            width: video ? scale.pick(0, 82, 106) : scale.pick(0, 58, 82), height: scale.pick(0, 58, 82)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.white.opacity(0.18)))
                        .id(art.key).transition(.opacity)
                    }
                    VStack(alignment: .leading, spacing: 5) {
                        if let info, !info.title.isEmpty {
                            TrackTitle(value: info.title, marquee: animate && m.fx.marquee)
                                .id(info.identity).transition(.opacity)
                        }
                        if !details.isEmpty {
                            HStack(spacing: 5) {
                                if animate && active && m.fx.equalizer {
                                    Equalizer(tint: accent)
                                } else {
                                    Image(systemName: video ? "play.rectangle.fill" : "waveform")
                                }
                                Text(verbatim: details).lineLimit(1).truncationMode(.middle)
                            }.font(.system(size: 11.5, weight: .medium)).foregroundStyle(accent).help(details)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.animation(change ? .easeInOut(duration: 0.3) : nil, value: info?.identity)
                    .animation(change ? .easeInOut(duration: 0.3) : nil, value: artworkID)
            }
            if let info, info.position != nil || info.duration != nil {
                TimeBar(info: info, color: accent, enabled: m.fx.seek && info.canSeek) { m.seek(info, fraction: $0) }
            }
            HStack(spacing: 4) {
                ForEach(m.players, id: \.self) { player in
                    let title = URL(fileURLWithPath: player).deletingPathExtension().lastPathComponent
                    Button {
                        m.open(player)
                    } label: {
                        badge(player, size: 35)
                            .overlay {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(player == path ? accent : .clear, lineWidth: 1.4)
                            }
                    }.help(title).accessibilityLabel(title)
                }
                Spacer(minLength: 3)
                mediaButton("backward.end.fill", tr("Предыдущий трек"), key: .previous)
                mediaButton(
                    active ? "pause.fill" : "play.fill", active ? tr("Пауза") : tr("Воспроизвести или приостановить"),
                    key: .play)
                mediaButton("forward.end.fill", tr("Следующий трек"), key: .next)
            }
        }.padding(.horizontal, 13).padding(.vertical, scale.pick(6, 11, 16))
            .background {
                ZStack {
                    if m.fx.blur, let art {
                        GeometryReader { g in
                            Image(decorative: art.backdrop, scale: 1).resizable().interpolation(.high).frame(
                                width: g.size.width, height: g.size.height
                            )
                            .blur(radius: 26, opaque: true).overlay(.black.opacity(0.70))
                            .id(art.key).transition(.opacity)
                        }
                    }
                    LinearGradient(
                        colors: [Color.lilac.opacity(0.17), .white.opacity(0.06), mint.opacity(0.115)],
                        startPoint: .topLeading, endPoint: .bottomTrailing)
                }.clipShape(RoundedRectangle(cornerRadius: 17))
                    .animation(change ? .easeInOut(duration: 0.3) : nil, value: artworkID)
            }
            .overlay(RoundedRectangle(cornerRadius: 17).strokeBorder(glint, lineWidth: 0.8))
    }
    @ViewBuilder private var calendar: some View {
        TimelineView(.periodic(from: .now, by: 15)) { time in
            let rows = m.calendarRows(at: time.date)
            if !m.connected || !rows.isEmpty { calendarList(rows) }
        }
    }
    private func calendarList(_ rows: [AgendaRow]) -> some View {
        Button {
            m.calendarTapped()
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Image(systemName: "calendar").foregroundStyle(mint)
                    Text(tr(m.calendarLabel)).font(.system(size: 14, weight: .semibold))
                    Spacer()
                    Image(systemName: "arrow.up.right").foregroundStyle(.white.opacity(0.58)).font(.caption)
                }.frame(height: 20)
                ForEach(rows.indices.prefix(m.board.size(.calendar).pick(1, 3, 6)), id: \.self) { i in
                    let event = rows[i]
                    HStack(spacing: 8) {
                        Text(event.time).font(.system(size: 12, weight: .medium)).monospacedDigit()
                            .foregroundStyle(mint).frame(
                                width: rows.contains(where: { $0.time.count > 5 }) ? 62 : 42, alignment: .leading)
                        Text(event.title).font(.system(size: 13)).foregroundStyle(.white.opacity(0.91))
                            .lineLimit(1).truncationMode(.tail)
                    }.frame(height: m.board.size(.calendar).pick(16, 19, 26)).help(event.time + "  " + event.title)
                }
            }.panelCard()
        }
    }
    private func commit() {
        guard m.shelf.addTask(m.draft, due: m.draftDue, reminder: m.draftReminder, project: m.workspace.selected) else {
            return
        }
        m.draftReminder = nil
        m.draftDue = nil
        m.draft = ""
        focus = false
    }
    private var tasks: some View {
        VStack(spacing: 6) {
            HStack {
                Image(systemName: "checklist").foregroundStyle(mint)
                Text(tr("Задачи")).font(.system(size: 14, weight: .semibold))
                let count = m.currentTasks.filter { !$0.done }.count
                if count > 0 {
                    Text(String(count)).font(.system(size: 11, weight: .semibold)).monospacedDigit()
                        .foregroundStyle(mint).padding(.horizontal, 6).padding(.vertical, 2)
                        .background(mint.opacity(0.12), in: Capsule())
                }
                Spacer()
                AlertAccess(alerts: m.alerts, tint: mint)
            }.padding(.horizontal, 9)
            HStack(spacing: 3) {
                TextField(tr("Новая задача"), text: $m.draft).help(tr("Созвон завтра в 15:00 за 30 минут #Demo"))
                    .focused(
                        $focus
                    ).textFieldStyle(.plain)
                    .onTapGesture { focus = true }
                    .onSubmit { commit() }.onChange(of: focus) { _, value in m.typing = value }
                DeadlineButton(model: m, id: m.draftID, due: m.draftDue, reminder: m.draftReminder, tint: mint) {
                    DispatchQueue.main.async { focus = true }
                }
                tool("plus.circle.fill", tr("Добавить задачу")) { commit() }.foregroundStyle(mint)
            }.padding(.leading, 11).padding(.trailing, 3).frame(height: 36)
                .background(faint, in: RoundedRectangle(cornerRadius: 10))
                .overlay(
                    RoundedRectangle(cornerRadius: 10).strokeBorder(focus ? mint.opacity(0.7) : .white.opacity(0.08)))
            let tasks = m.currentTasks
            let countLimit = m.board.mini ? 2 : m.board.size(.tasks).pick(3, 5, 10)
            let visible = Set(tasks.prefix(m.expandedTasks ? tasks.count : countLimit).map(\.id))
            ForEach($m.shelf.tasks) { $task in
                if visible.contains(task.id) || task.id == m.highlightedTask {
                    TaskCard(m: m, task: $task, size: m.board.size(.tasks), tint: mint, animate: animate).id(task.id)
                }
            }
            if tasks.count > countLimit {
                Button(m.expandedTasks ? tr("Свернуть список") : tr("Ещё %@", String(tasks.count - countLimit))) {
                    m.expandedTasks.toggle()
                }.font(.caption).foregroundStyle(mint)
            }
        }.padding(.vertical, 6).background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 14))
            .onChange(of: m.workspace.selected) { m.expandedTasks = false }
    }
    private var metrics: some View {
        Footer(metrics: m.metrics, mint: mint, fx: m.fx, live: animate, size: m.board.size(.metrics)) {
            m.open("/System/Applications/Utilities/Activity Monitor.app")
        }
    }

    @ViewBuilder private func widget(_ key: SectionID) -> some View {
        WidgetFrame(m: m, section: key, tint: mint) {
            switch key {
            case .apps: if m.editing || !m.shelf.apps.isEmpty { shortcuts(key) }
            case .folders: shortcuts(key)
            case .player:
                if m.media != nil || !m.playback.playing.isEmpty || !m.playback.output.isEmpty { music }
            case .limits: Limits(store: m.limits, accent: mint, size: m.board.size(key))
            case .calendar: if !m.connected || !m.agenda.isEmpty { calendar }
            case .tasks: tasks
            case .metrics: metrics
            case .clipboard: ClipWidget(m: m, clips: m.clips, size: m.board.size(key), tint: mint)
            case .ssh, .git, .web, .devices:
                ToolWidget(m: m, store: m.tools, section: key, size: m.board.size(key), tint: mint)
            }
        }
    }

    private var pageContent: some View {
        let items = m.blocks.filter { !($0 == .metrics && m.fixedFooter) }
        return VStack(spacing: m.fx.gap) {
            if m.visible && !m.editing && (m.workspace.selected != nil || m.nowEnabled) {
                NowCard(m: m, tools: m.tools, limits: m.limits, tint: mint)
            }
            ForEach(items, id: \.self) { section in
                if m.editing || section != .folders || (m.workspace.selected == nil && !m.shelf.folders.isEmpty) {
                    widget(section)
                }
            }
            if items.isEmpty { Color.clear.frame(height: 1) }
        }.padding(.vertical, 3)
    }
    private var panelContents: some View {
        VStack(spacing: 9) {
            header
            if !m.privacy && m.modes.focus == nil && m.drawer == nil && m.settings == nil && !m.editing
                && (m.board.mini || !m.blocks.isEmpty || !m.board.page(1 - m.page).filter(m.shows).isEmpty)
            {
                PageBar(m: m, tint: mint)
            }
            if !m.privacy && m.accessNotice && m.settings == nil {
                Button {
                    Model.accessibilitySettings()
                } label: {
                    Label(tr("Открыть универсальный доступ"), systemImage: "arrow.up.forward.app").foregroundStyle(
                        .orange)
                }
            }
            if !m.privacy && !m.message.isEmpty && m.settings == nil {
                Button {
                    m.message = ""
                } label: {
                    Text(m.message).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true).lineLimit(4)
                }
            }
            ScrollViewReader { proxy in
                PanelScroll(fit: m.fit, presentation: m.presentation) {
                    if m.privacy {
                        Label(tr("Приватный режим"), systemImage: "eye.slash").font(.caption).padding(6)
                    } else if let tab = m.settings {
                        StyleEditor(
                            language: $m.language, look: $m.appearance, board: $m.board, fx: $m.fx, live: m.visible,
                            metrics: m.metrics,
                            tab: tab
                        ) { m.settings = $0 }
                    } else if let drawer = m.drawer {
                        DrawerView(m: m, drawer: drawer).id(drawer)
                    } else if m.modes.focus != nil {
                        FocusView(m: m)
                    } else {
                        pageContent.id(m.board.mini && m.highlightedResource == nil ? 2 : m.page)
                    }
                }.id(m.settings)
                    .task(id: m.highlightedResource) {
                        guard let key = m.highlightedResource else { return }
                        do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
                        proxy.scrollTo(key, anchor: .center)
                    }
                    .task(id: m.highlightedTask) {
                        guard let id = m.highlightedTask else { return }
                        do { try await Task.sleep(for: .milliseconds(240)) } catch { return }
                        proxy.scrollTo(id, anchor: .center)
                    }
            }
            if !m.privacy && m.modes.focus == nil && m.drawer == nil && m.settings == nil && m.fixedFooter {
                widget(.metrics)
            }
        }
    }

    var body: some View {
        ZStack {
            if m.waitingForFile {
                PocketFileTarget(model: m).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                panelContents.padding(16)
            }
        }
        .frame(width: PanelLayout.width)
        .contentShape(Rectangle())
        .background(
            Surface(
                style: m.appearance.panel, fx: m.fx, board: m.board, hour: m.hour,
                artwork: m.fx.artTint ? m.media?.art : nil)
        )
        .clipShape(RoundedRectangle(cornerRadius: m.fx.radius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: m.fx.radius, style: .continuous).strokeBorder(glint, lineWidth: 1))
        .overlay {
            if (dropping || m.waitingForFile) && m.allowsPocketDrop {
                ZStack {
                    if !m.waitingForFile {
                        RoundedRectangle(cornerRadius: m.fx.radius).fill(.black.opacity(0.84))
                    }
                    RoundedRectangle(cornerRadius: max(6, m.fx.radius - 7))
                        .strokeBorder(mint, style: StrokeStyle(lineWidth: 1.5, dash: [6, 5])).padding(7)
                    VStack(spacing: 8) {
                        Image(systemName: "tray.and.arrow.down.fill").font(.system(size: 30)).foregroundStyle(mint)
                        Text(tr("Карман")).font(.system(size: 16, weight: .semibold))
                        Text(tr("Отпусти здесь")).font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                }.allowsHitTesting(false)
            }
        }
        .onDrop(of: m.waitingForFile ? [] : [UTType.fileURL, .url, .plainText, .image], isTargeted: $dropping, perform: m.receive)
        .modifier(GlassMotion(enabled: animate && m.fx.shine, strength: m.fx.glow, tint: mint, radius: m.fx.radius))
        .font(.system(size: 13)).buttonStyle(Hover()).foregroundStyle(.white)
        .environment(\.colorScheme, .dark).environment(\.locale, Localization.shared.locale)
    }
}

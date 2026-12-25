import SwiftUI
import AppKit

private let lilac = Color(red: 0.75, green: 0.71, blue: 1)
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

private struct Glass: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        view.appearance = NSAppearance(named: .darkAqua)
        return view
    }
    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

struct Dashboard: View {
    @ObservedObject var m: Model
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
                focus = false
                if m.settings == .clock { m.settings = nil }
                else { m.customize(.clock) }
            } label: {
                ClockDisplay(style: m.appearance.clock, visible: m.visible, flip: animate && m.fx.digits)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(minHeight: 36)
            }.focused($clockFocused).focusEffectDisabled()
                .overlay { if clockFocused { RoundedRectangle(cornerRadius: 9).stroke(mint.opacity(0.5), lineWidth: 1).allowsHitTesting(false) } }
                .help("Настроить часы и оформление")
            if m.settings != nil {
                Button { m.settings = nil } label: {
                    Text("Готово").fontWeight(.semibold).foregroundStyle(.black.opacity(0.86))
                        .padding(.horizontal, 10).frame(height: 30)
                        .background(mint, in: Capsule())
                }.clipShape(Capsule())
            } else {
                tool(m.editing ? "checkmark.circle.fill" : "slider.horizontal.3", m.editing ? "Готово" : (m.board.mini || m.page == 1 ? "Виджеты" : "Изменить ярлыки")) {
                    focus = false
                    if !m.editing && (m.board.mini || m.page == 1) { m.customize(.panel) }
                    else { m.editing.toggle(); m.refreshBoard() }
                }.foregroundStyle(m.editing ? mint : Color.white)
                tool("xmark", "Скрыть панель") { m.hide() }.foregroundStyle(.secondary)
            }
        }
    }
    private func shortcuts(_ key: SectionID) -> some View {
        VStack(spacing: 10) {
            if m.editing && key == .apps {
                Text("Минус убирает только ярлык").foregroundStyle(mint)
            }
            if key == .apps {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: m.board.size(.apps).pick(7,6,5)), spacing: 4) {
                    ForEach(m.shelf.apps, id: \.self) { path in
                        Button {
                            if m.editing { m.shelf.apps.removeAll { $0 == path } }
                            else { m.open(path) }
                        } label: {
                            badge(path, size: m.board.size(.apps).pick(34,43,51)).overlay(alignment: .topTrailing) {
                                if m.editing { Image(systemName: "minus.circle.fill").symbolRenderingMode(.palette).foregroundStyle(.white, .red) }
                            }
                        }.help(URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent)
                    }
                    if m.editing || m.shelf.apps.isEmpty {
                        tool("plus", "Добавить приложения") { m.select(app: true) }
                    }
                }
            }
            if key == .folders {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                    ForEach(m.shelf.folders, id: \.self) { path in
                        Button {
                            if m.editing { m.shelf.folders.removeAll { $0 == path } }
                            else { m.open(path, editor: NSEvent.modifierFlags.contains(.option)) }
                        } label: {
                            HStack(spacing: 7) {
                                Image(systemName: m.editing ? "minus.circle.fill" : "folder.fill")
                                    .foregroundStyle(m.editing ? .red : Color(red: 0.53, green: 0.80, blue: 1))
                                Text(Shelf.label(path)).font(.system(size: 13, weight: .medium)).lineLimit(1)
                                Spacer(minLength: 0)
                            }.padding(.horizontal, 10).frame(height: m.board.size(.folders).pick(27,34,42)).background(faint, in: RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.white.opacity(0.10), lineWidth: 0.6))
                        }.help(m.editing ? "Убрать ярлык" : path + "\n⌥ + клик открывает в Cursor")
                    }
                    if m.editing || m.shelf.folders.isEmpty {
                        Button { m.select(app: false) } label: {
                            Label("Добавить", systemImage: "plus").frame(maxWidth: .infinity).frame(height: 34)
                        }.foregroundStyle(mint)
                    }
                }
            }
        }
    }
    private func mediaButton(_ symbol: String, _ title: String, key: MediaKey) -> some View {
        let main = key == .play
        return Button { m.send(key) } label: {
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
        let status = info?.playing == false ? "Пауза" : video ? "Видео" : active ? "Играет" : "Аудиовыход"
        let details = [name, info?.artist, name == nil && info == nil ? nil : status].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "  ·  ")
        let accent = active ? mint : lilac
        let art = info?.art
        let change = animate && m.fx.dissolve
        let artworkID = art?.key ?? 0
        return VStack(alignment: .leading, spacing: 7) {
            if info != nil || !details.isEmpty {
                HStack(spacing: 10) {
                    if scale != .small, m.fx.cover, let art {
                        art.cover.scaledToFill().frame(width: video ? scale.pick(0,82,106) : scale.pick(0,58,82), height: scale.pick(0,58,82))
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
                                if animate && active && m.fx.equalizer { Equalizer(tint: accent) }
                                else { Image(systemName: video ? "play.rectangle.fill" : "waveform") }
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
                    Button { m.open(player) } label: {
                        badge(player, size: 35)
                            .overlay {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(player == path ? accent : .clear, lineWidth: 1.4)
                            }
                    }.help(title).accessibilityLabel(title)
                }
                Spacer(minLength: 3)
                mediaButton("backward.end.fill", "Предыдущий трек", key: .previous)
                mediaButton(active ? "pause.fill" : "play.fill", active ? "Пауза" : "Воспроизвести или приостановить", key: .play)
                mediaButton("forward.end.fill", "Следующий трек", key: .next)
            }
        }.padding(.horizontal, 13).padding(.vertical, scale.pick(6,11,16))
            .background {
                ZStack {
                    if m.fx.blur, let art {
                        GeometryReader { g in
                            Image(decorative: art.backdrop, scale: 1).resizable().interpolation(.high).frame(width: g.size.width, height: g.size.height)
                                .blur(radius: 26, opaque: true).overlay(.black.opacity(0.70))
                                .id(art.key).transition(.opacity)
                        }
                    }
                    LinearGradient(colors: [lilac.opacity(0.17), .white.opacity(0.06), mint.opacity(0.115)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                }.clipShape(RoundedRectangle(cornerRadius: 17))
                 .animation(change ? .easeInOut(duration: 0.3) : nil, value: artworkID)
            }
            .overlay(RoundedRectangle(cornerRadius: 17).strokeBorder(glint, lineWidth: 0.8))
    }
    private var calendar: some View {
        Button { m.calendarTapped() } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Image(systemName: "calendar").foregroundStyle(lilac)
                    Text(m.calendarLabel).font(.system(size: 14, weight: .semibold))
                    Spacer()
                    Image(systemName: "arrow.up.right").foregroundStyle(.white.opacity(0.58)).font(.caption)
                }.frame(height: 20)
                if m.connected && m.agenda.isEmpty { Text("На сегодня всё").foregroundStyle(.secondary) }
                ForEach(m.agenda.indices.prefix(m.board.size(.calendar).pick(1,3,6)), id: \.self) { i in
                    let event = m.agenda[i]
                    HStack(spacing: 8) {
                        Text(event.time).font(.system(size: 12, weight: .medium)).monospacedDigit()
                            .foregroundStyle(lilac).frame(width: m.agenda.contains(where: { $0.time.count > 5 }) ? 62 : 42, alignment: .leading)
                        Text(event.title).font(.system(size: 13)).foregroundStyle(.white.opacity(0.91))
                            .lineLimit(1).truncationMode(.tail)
                    }.frame(height: m.board.size(.calendar).pick(16,19,26)).help(event.time + "  " + event.title)
                }
            }.padding(.horizontal, 8).padding(.vertical, 5)
        }
    }
    private func commit() {
        guard !m.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        guard let item = QuickTask.parse(m.draft, due: m.draftDue, reminder: m.draftReminder) else { return }
        m.shelf.tasks.insert(item,at:0)
        m.draftReminder = nil
        m.draftDue = nil
        m.draft = ""
        focus = false
    }
    private var tasks: some View {
        VStack(spacing: 6) {
            HStack {
                Image(systemName: "checklist").foregroundStyle(mint)
                Text("Задачи").font(.system(size: 14, weight: .semibold))
                let count = m.shelf.tasks.filter { !$0.done }.count
                if count > 0 {
                    Text(String(count)).font(.system(size: 11, weight: .semibold)).monospacedDigit()
                        .foregroundStyle(mint).padding(.horizontal, 6).padding(.vertical, 2)
                        .background(mint.opacity(0.12), in: Capsule())
                }
                Spacer()
                AlertAccess(alerts: m.alerts, tint: mint)
            }.padding(.horizontal, 9)
            HStack(spacing: 3) {
                TextField("Новая задача", text: $m.draft).help("Созвон завтра в 15:00 за 30 минут #Demo").focused($focus).textFieldStyle(.plain)
                    .onTapGesture { focus = true }
                    .onSubmit { commit() }.onChange(of: focus) { _, value in m.typing = value }
                DeadlineButton(model: m, id: m.draftID, due: m.draftDue, reminder: m.draftReminder, tint: mint) {
                    DispatchQueue.main.async { focus = true }
                }
                tool("plus.circle.fill", "Добавить задачу") { commit() }.foregroundStyle(mint)
            }.padding(.leading, 11).padding(.trailing, 3).frame(height: 36)
                .background(faint, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(focus ? mint.opacity(0.7) : .white.opacity(0.08)))
            ForEach($m.shelf.tasks) { $task in
                TaskCard(m:m,task:$task,size:m.board.size(.tasks),tint:mint,animate:animate).id(task.id)
            }
        }
    }
    private var metrics: some View {
        Footer(metrics:m.metrics, mint:mint, fx:m.fx, live:animate, size:m.board.size(.metrics)) {
            m.open("/System/Applications/Utilities/Activity Monitor.app")
        }
    }

    @ViewBuilder private func widget(_ key: SectionID) -> some View {
        WidgetFrame(m:m,section:key,tint:mint) {
            switch key {
            case .apps, .folders: shortcuts(key)
            case .player: music
            case .limits: Limits(store:m.limits,accent:mint,size:m.board.size(key))
            case .calendar: calendar
            case .tasks: tasks
            case .metrics: metrics
            case .clipboard: ClipWidget(m:m,clips:m.clips,size:m.board.size(key),tint:mint)
            case .ssh, .git, .web, .devices:
                ToolWidget(m:m,store:m.tools,section:key,size:m.board.size(key),tint:mint)
            }
        }
    }

    private var pageContent: some View {
        let items = m.blocks.filter { !($0 == .metrics && m.fixedFooter) }
        return VStack(spacing:m.fx.gap) {
            ForEach(items,id:\.self) { section in widget(section) }
            if items.isEmpty { Color.clear.frame(height:1) }
        }.padding(.vertical,3)
    }
    var body: some View {
        VStack(spacing: 9) {
            header
            if m.settings == nil && !m.editing && !m.blocks.isEmpty || (m.settings == nil && !m.editing && !m.board.page(1-m.page).filter(m.shows).isEmpty) { PageBar(m:m,tint:mint) }
            if m.accessNotice && m.settings == nil {
                Button { Model.accessibilitySettings() } label: {
                    Label("Открыть универсальный доступ", systemImage: "arrow.up.forward.app").foregroundStyle(.orange)
                }
            }
            if !m.message.isEmpty && m.settings == nil {
                Button { m.message = "" } label: {
                    Text(m.message).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true).lineLimit(4)
                }
            }
            ScrollViewReader { proxy in
                PanelScroll(fit: m.fit) {
                    if let tab = m.settings {
                        StyleEditor(look: $m.appearance, board: $m.board, fx: $m.fx, live: m.visible, metrics: m.metrics, tab: tab) { m.settings = $0 }
                    } else {
                        pageContent.id(m.board.mini && m.highlightedResource == nil ? 2 : m.page)
                    }
                }.id(m.settings)
                    .task(id: m.highlightedResource) {
                        guard let key = m.highlightedResource else { return }
                        do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
                        proxy.scrollTo(key,anchor:.center)
                    }
                    .task(id: m.highlightedTask) {
                        guard let id = m.highlightedTask else { return }
                        do { try await Task.sleep(for: .milliseconds(240)) } catch { return }
                        proxy.scrollTo(id, anchor: .center)
                    }
            }
            if m.settings == nil && m.fixedFooter { widget(.metrics) }
        }
        .padding(16).frame(width: PanelLayout.width)
        .background(Surface(style: m.appearance.panel, fx: m.fx, board: m.board, hour: m.hour, artwork: m.fx.artTint ? m.media?.art : nil))
        .clipShape(RoundedRectangle(cornerRadius: m.fx.radius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: m.fx.radius, style: .continuous).strokeBorder(glint, lineWidth: 1))
        .modifier(GlassMotion(enabled: animate && m.fx.shine, strength: m.fx.glow, tint: mint, radius: m.fx.radius))
        .font(.system(size: 13)).buttonStyle(Hover()).foregroundStyle(.white)
        .environment(\.colorScheme, .dark).environment(\.locale, Locale(identifier: "ru_RU"))
    }
}

private struct Trend: View {
    let history: UsageHistory
    let color: Color
    let memory: Bool

    var body: some View {
        Canvas { context, size in
            let samples = history.readings
            guard let last = samples.last else { return }
            let values = samples.map { memory ? $0.ram : $0.cpu }
            let low = values.min() ?? 0
            let high = values.max() ?? 100
            let span = memory ? max(1, (high - low) * 1.25) : 100
            let base = memory ? max(0, (high + low - span) / 2) : 0
            let floor = size.height - 2
            let points = samples.indices.map { i -> CGPoint in
                let phase = 1 - (last.time - samples[i].time) / UsageHistory.duration
                let level = (values[i] - base) / span
                return CGPoint(x: 2 + (size.width - 4) * phase, y: floor - (floor - 2) * level)
            }
            guard let first = points.first, let end = points.last else { return }
            var line = Path()
            line.move(to: first)
            for p in points.dropFirst() { line.addLine(to: p) }
            var area = line
            area.addLine(to: CGPoint(x: end.x, y: size.height))
            area.addLine(to: CGPoint(x: first.x, y: size.height))
            area.closeSubpath()
            context.fill(area, with: .linearGradient(Gradient(colors: [color.opacity(0.4), color.opacity(0.03)]),
                                                     startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            context.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
            context.fill(Path(ellipseIn: CGRect(x: end.x - 2, y: end.y - 2, width: 4, height: 4)), with: .color(color))
        }
    }
}

struct Footer: View {
    @ObservedObject var metrics: Metrics
    let mint: Color
    let fx: Effects
    let live: Bool
    var size: WidgetSize = .medium
    let open: () -> Void

    private func tone(_ load: Double?, _ normal: Color) -> Color {
        guard fx.warnings, let load else { return normal }
        if load >= 0.93 { return Color(red: 1, green: 0.45, blue: 0.43) }
        return load >= 0.8 ? Hue.gold.color : normal
    }

    private func metric<Graph: View>(_ title: String, icon: String, value: String, color: Color,
                                     fraction: Double?, hint: String, @ViewBuilder graph: () -> Graph) -> some View {
        VStack(alignment: fx.chart == .rings ? .center : .leading, spacing: 4) {
            if fx.chart == .rings && size != .small { GaugeRing(fraction: fraction, color: color, icon: icon) }
            HStack(spacing: 4) {
                if fx.chart == .plot { Image(systemName: icon).foregroundStyle(color) }
                Text(title).foregroundStyle(.white.opacity(0.78))
            }.font(.system(size: 11, weight: .medium)).lineLimit(1)
            Text(value).font(.system(size: size.pick(14,16,18), weight: .semibold, design: .rounded)).monospacedDigit().foregroundStyle(color)
            if fx.chart == .plot && size != .small { graph().frame(height: size == .large ? 39 : 23).accessibilityHidden(true) }
        }.frame(maxWidth: .infinity, alignment: fx.chart == .rings ? .center : .leading)
            .contentShape(Rectangle()).help(fx.hints ? hint : "")
    }

    var body: some View {
        let s = metrics.value
        let cpu = s.cpu.map { Double($0) / 100 }
        let ram = s.ram.map { $0 * 1073741824 / Double(ProcessInfo.processInfo.physicalMemory) }
        let a = tone(cpu, mint), b = tone(ram, lilac), c = tone(s.availableRatio.map { 1 - $0 }, Hue.sky.color)
        let history = s.history.readings
        let cpuPeak = history.map(\.cpu).max().map { String(Int($0)) + "%" } ?? "…"
        let ramPeak = history.map(\.ram).max().map { String(format: "%.1f ГБ", $0) } ?? "…"
        return Button(action: open) {
            VStack(spacing: 9) {
                HStack(spacing: 14) {
                    metric("CPU", icon: "cpu", value: s.cpu.map { "\($0) %" } ?? "…", color: a, fraction: cpu,
                           hint: "Пик CPU за минуту — " + cpuPeak) {
                        Trend(history: s.history, color: a, memory: false)
                    }
                    metric("Память", icon: "memorychip", value: s.ram.map { String(format: "%.1f ГБ", $0) } ?? "…", color: b,
                           fraction: ram, hint: "Пик занятой памяти за минуту ≈ " + ramPeak) {
                        Trend(history: s.history, color: b, memory: true)
                    }
                    metric("Свободно", icon: "internaldrive", value: s.free.map { "\($0) ГБ" } ?? "…", color: c,
                           fraction: s.availableRatio, hint: s.availableRatio.map { "На диске свободно \(Int(($0 * 100).rounded())) %" } ?? "Нет данных") {
                        Canvas { context, size in
                            let ratio = s.availableRatio ?? 0
                            let step = size.width / 20
                            for i in 0..<20 {
                                let rect = CGRect(x: CGFloat(i) * step, y: 5, width: step - 1.4, height: 13)
                                let color = Double(i) + 0.5 <= ratio * 20 ? c : Color.white.opacity(0.18)
                                context.fill(Path(roundedRect: rect, cornerRadius: 1.2), with: .color(color))
                            }
                        }
                    }
                }
                if size != .small && fx.battery, let battery = s.battery {
                    BatteryLine(state: battery, tint: tone(1 - Double(battery.percent) / 100, mint), pulse: live && fx.chargePulse)
                }
            }.padding(.horizontal, 10).padding(.vertical, 9).background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14))
        }.accessibilityLabel("Открыть Мониторинг системы")
    }
}

private struct PanelScroll<Items: View>: View {
    let fit: (CGFloat, CGFloat) -> Void
    @ViewBuilder let items: () -> Items
    @State private var bounds = CGRect.zero
    @State private var visible = false
    @State private var motion = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { viewport in
            ScrollView(.vertical, showsIndicators: false) {
                items()
                    .frame(maxWidth: .infinity)
                    .onGeometryChange(for: CGRect.self) { proxy in
                        proxy.frame(in: .named("shelfScroll"))
                    } action: { next in
                        if bounds.height > 0 && abs(next.minY - bounds.minY) > 0.1 {
                            visible = true
                            motion += 1
                        }
                        bounds = next
                    }
            }
            .coordinateSpace(name: "shelfScroll")
            .scrollIndicators(.hidden, axes: .vertical)
            .scrollBounceBehavior(.basedOnSize)
            .frame(width: viewport.size.width, height: viewport.size.height)
            .overlay(alignment: .topTrailing) {
                if let bar = PanelLayout.thumb(content: bounds.height, viewport: viewport.size.height, offset: -bounds.minY) {
                    Capsule().fill(.white.opacity(0.36))
                        .frame(width: bar.width, height: bar.height)
                        .offset(x: 9, y: bar.minY)
                        .opacity(visible ? 1 : 0)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .task(id: CGSize(width: bounds.height, height: viewport.size.height)) {
                guard !Task.isCancelled else { return }
                fit(bounds.height, viewport.size.height)
            }
            .task(id: motion) {
                guard visible else { return }
                do { try await Task.sleep(for: .milliseconds(500)) } catch { return }
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) { visible = false }
            }
        }
    }
}

private let glint = LinearGradient(colors: [.white.opacity(0.42), .white.opacity(0.09), .white.opacity(0.04), .white.opacity(0.20)],
                                  startPoint: .topLeading, endPoint: .bottomTrailing)

private struct Surface: View {
    let style: PanelStyle
    let fx: Effects
    let board: Board
    let hour: Int
    let artwork: Artwork?
    private var colors: [Color] { board.theme(fx.theme, hour: hour).colors }
    private var shade: Double {
        switch style.glass {
        case .light: return 0.29
        case .regular: return 0.46
        case .dense: return 0.84
        }
    }
    @Environment(\.accessibilityReduceTransparency) private var opaque
    var shape: RoundedRectangle { RoundedRectangle(cornerRadius: fx.radius, style: .continuous) }
    var body: some View {
        ZStack {
            if opaque {
                Color(red: 0.10, green: 0.115, blue: 0.15)
            } else if #available(macOS 26, *) {
                Color.clear.glassEffect(.regular, in: shape)
            } else {
                Glass()
            }
            LinearGradient(colors: [colors[0].opacity(opaque ? 0.5 : shade), colors[1].opacity(opaque ? 0.6 : shade + 0.14)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            if board.dynamic && !opaque {
                let sky: Color = hour < 6 ? .indigo : hour < 10 ? .orange : hour < 17 ? .cyan : hour < 21 ? .pink : .purple
                RadialGradient(colors:[sky.opacity(0.29),.clear],center:UnitPoint(x: Double(hour)/24, y:0.09),startRadius:0,endRadius:420)
            }
            if let artwork, !opaque {
                LinearGradient(colors: [artwork.tint.opacity(0.25), .clear, artwork.tint.opacity(0.10)],
                               startPoint: .topTrailing, endPoint: .bottomLeading)
            }
            RadialGradient(colors: [style.accent.color.opacity(opaque ? 0 : 0.12), .clear], center: .topLeading, startRadius: 0, endRadius: 330)
        }
    }
}

private struct TimeBar: View {
    let info: MediaInfo
    let color: Color
    let enabled: Bool
    let seek: (Double) -> Void
    @State private var over = false
    var body: some View {
        Group {
            if info.rate > 0, info.position != nil {
                TimelineView(.periodic(from: Date(), by: 0.5)) { tick in
                    track(at: tick.date)
                }
            } else { track(at: info.timestamp) }
        }.font(.system(size: 11, weight: .medium, design: .rounded)).monospacedDigit()
            .foregroundStyle(.white.opacity(0.9))
    }

    @ViewBuilder private func track(at now: Date) -> some View {
        let elapsed = info.elapsed(at: now)
        HStack(spacing: 8) {
            if let elapsed { Text(MediaInfo.clock(elapsed)).fixedSize() }
            if let elapsed, let length = info.duration {
                GeometryReader { proxy in
                    let width = proxy.size.width * min(1, elapsed / length)
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.2))
                        Capsule().fill(color).frame(width: width)
                        if enabled && over { Circle().fill(color).frame(width: 9, height: 9).offset(x: max(0,width - 4.5)) }
                    }.frame(height: enabled && over ? 6 : 4)
                     .frame(maxHeight: .infinity)
                     .contentShape(Rectangle())
                     .onHover { over = $0 }
                     .onTapGesture(coordinateSpace: .local) { p in
                         if enabled { seek(p.x / max(1, proxy.size.width)) }
                     }.help(enabled ? "Нажми для перемотки" : "Позиция воспроизведения")
                }.frame(height: 16)
            }
            if let length = info.duration {
                Text((elapsed == nil ? "Длительность  " : "") + MediaInfo.clock(length)).fixedSize()
            }
        }.accessibilityElement(children: .combine)
    }
}

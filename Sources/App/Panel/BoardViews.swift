import SwiftUI

extension Model {
    var preferredScreen: NSScreen? {
        guard let key = modes.screen else { return nil }
        return NSScreen.screens.first { $0.displayKey == key }
    }
    var blocks: [SectionID] {
        if privacy || modes.focus != nil { return [] }
        if editing { return [.apps, .folders] }
        if board.mini && highlightedResource == nil {
            return [SectionID.player, .tasks].filter { shows($0) || ($0 == .tasks && highlightedTask != nil) }
        }
        return board.page(page).filter {
            shows($0) || $0 == highlightedResource || ($0 == .tasks && highlightedTask != nil)
        }
    }
    func folded(_ key: SectionID) -> Bool {
        highlightedResource != key && !board.mini && !editing && board.folded.contains(key)
            && !(key == .tasks && highlightedTask != nil)
    }
    func active(_ key: SectionID) -> Bool { blocks.contains(key) && !folded(key) }
    var fixedFooter: Bool { blocks.last == .metrics && !folded(.metrics) }
    func switchPage(_ to: Int) {
        guard !privacy, modes.focus == nil, drawer == nil && settings == nil && !editing && !modal && scheduling == nil
        else { return }
        highlightedResource = nil
        typing = false
        if board.mini { board.mini = false }
        page = min(1, max(0, to))
    }
    func refreshBoard() {
        guard visible && drawer == nil && settings == nil else { return }
        if workspace.selected != nil && shows(.git) && !privacy && modes.focus == nil {
            tools.reload(.git, paths: shelf.folders)
        }
        if active(.player) {
            startMedia()
            updatePlayback()
        } else {
            stopMedia()
        }
        refresh(force: true)
        for key in [SectionID.git, .ssh, .devices, .web] where active(key) { tools.reload(key, paths: shelf.folders) }
    }
    func backgroundRefresh() {
        if shows(.ssh) && tools.endpoints.sshMonitor { tools.reload(.ssh) }
        if shows(.web) && tools.endpoints.monitor { tools.reload(.web) }
        #if !QA
            tools.monitor.tick(tools, web: shows(.web), ssh: shows(.ssh))
        #endif
        if visible && drawer == nil && settings == nil {
            if workspace.selected != nil && shows(.git) && !privacy && modes.focus == nil {
                tools.reload(.git, paths: shelf.folders)
            }
            for key in [SectionID.git, .devices, .web] where active(key) { tools.reload(key, paths: shelf.folders) }
        }
    }
}

struct PageBar: View {
    @ObservedObject var m: Model
    let tint: Color
    var body: some View {
        HStack(spacing: 4) {
            Button {
                m.drawer = .tray
            } label: {
                Image(systemName: m.tray.items.isEmpty ? "tray" : "tray.full.fill")
                    .font(.system(size: 14, weight: .medium))
                    .frame(width: 28, height: 25)
            }
            .help(tr("Карман")).accessibilityLabel(tr("Карман"))
            .accessibilityValue(String(m.tray.items.count))
            if m.board.mini && m.highlightedResource == nil {
                Button {
                    m.board.mini = false
                } label: {
                    Label(tr("Все виджеты"), systemImage: "arrow.up.left.and.arrow.down.right").frame(height: 21)
                }
                Spacer()
            } else {
                ForEach(0...1, id: \.self) { i in
                    Button {
                        m.switchPage(i)
                    } label: {
                        Label(
                            i == 0 ? tr("Главная") : tr("Инструменты"),
                            systemImage: i == 0 ? "square.grid.2x2" : "wrench.and.screwdriver"
                        )
                        .frame(maxWidth: .infinity, minHeight: 25)
                        .foregroundStyle(m.page == i ? tint : Color.white.opacity(0.65))
                        .background(m.page == i ? tint.opacity(0.14) : .clear, in: RoundedRectangle(cornerRadius: 8))
                    }
                }
                Button {
                    m.highlightedResource = nil
                    m.board.mini = true
                } label: {
                    Image(systemName: "arrow.down.right.and.arrow.up.left").frame(width: 29, height: 25)
                }.help(tr("Мини-режим"))
            }
        }.font(.system(size: 11.5, weight: .semibold)).padding(2)
            .background(.white.opacity(m.board.mini ? 0 : 0.055), in: RoundedRectangle(cornerRadius: 10))
            .foregroundStyle(tint)
    }
}

struct BoardSetup: View {
    @Binding var board: Board
    @Binding var panel: PanelStyle
    let accent: Color
    @State private var page = 0
    @State private var target: SectionID?
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text(tr("Виджеты")).fontWeight(.semibold)
                Spacer()
                Text(tr("Перетаскивай за ≡")).font(.caption).foregroundStyle(.secondary)
            }
            Picker(tr("Экран"), selection: $page) {
                Text(tr("Главная")).tag(0)
                Text(tr("Инструменты")).tag(1)
            }.labelsHidden().pickerStyle(.segmented)
            VStack(spacing: 1) {
                ForEach(board.page(page), id: \.self) { key in
                    HStack(spacing: 5) {
                        Image(systemName: "line.3.horizontal").frame(width: 23, height: 30).contentShape(Rectangle())
                            .foregroundStyle(Color.white.opacity(0.65))
                            .draggable("kromka-widget:" + key.rawValue) { Text(key.label).padding(6) }
                        Text(key.label).font(.system(size: 12, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
                        Spacer(minLength: 0)
                        Menu {
                            ForEach(WidgetSize.allCases, id: \.self) { value in
                                Button(value.pick(tr("Компактный"), tr("Обычный"), tr("Крупный"))) {
                                    board.sizes[key] = value
                                }
                            }
                        } label: {
                            Text(board.size(key).rawValue).fontWeight(.bold).foregroundStyle(accent)
                                .frame(width: 25, height: 22).background(
                                    accent.opacity(0.11), in: RoundedRectangle(cornerRadius: 6))
                        }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help(tr("Размер"))
                        Button {
                            board.fold(key)
                        } label: {
                            Image(systemName: board.folded.contains(key) ? "chevron.right" : "chevron.down").frame(
                                width: 22, height: 26)
                        }.help(tr("Свернуть или развернуть"))
                        Button {
                            board.swapPage(key)
                        } label: {
                            Image(systemName: page == 0 ? "arrow.right.square" : "arrow.left.square").frame(
                                width: 23, height: 26)
                        }.help(tr("Перенести на другой экран"))
                        Toggle(
                            key.label,
                            isOn: Binding(
                                get: { panel.shows(key) },
                                set: { value in
                                    if value != panel.shows(key) { panel.toggle(key) }
                                })
                        ).labelsHidden().toggleStyle(.switch).controlSize(.small).tint(accent)
                    }.padding(.horizontal, 6).frame(height: 35)
                        .background(
                            target == key ? accent.opacity(0.22) : .clear, in: RoundedRectangle(cornerRadius: 9)
                        )
                        .dropDestination(for: String.self) { items, _ in
                            let prefix = "kromka-widget:"
                            guard let item = items.first, item.hasPrefix(prefix),
                                let source = SectionID(rawValue: String(item.dropFirst(prefix.count)))
                            else { return false }
                            board.move(source, to: key)
                            return true
                        } isTargeted: { over in
                            target = over ? key : nil
                        }
                }
                if board.page(page).isEmpty { Text(tr("Перенеси виджет с другого экрана")).font(.caption).padding(8) }
            }.background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 12))
        }
    }
}

struct AmbientSettings: View {
    @Binding var board: Board
    let tint: Color
    var body: some View {
        VStack(spacing: 8) {
            setting(tr("Тема по времени"), $board.auto)
            if board.auto {
                HStack {
                    selector("07:00", $board.day)
                    selector("20:00", $board.night)
                }.controlSize(.small)
            }
            setting(tr("Фон по времени суток"), $board.dynamic)
            setting(tr("Световой сигнал у края"), $board.edge)
        }.tint(tint)
    }
    private func setting(_ title: String, _ flag: Binding<Bool>) -> some View {
        Toggle(isOn: flag) {
            HStack {
                Text(title)
                Spacer()
            }
        }.toggleStyle(.switch).controlSize(.small)
    }
    private func selector(_ title: String, _ value: Binding<Theme>) -> some View {
        Picker(title, selection: value) {
            ForEach(Theme.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }
    }
}

struct WidgetFrame<Content: View>: View {
    @ObservedObject var m: Model
    let section: SectionID
    let tint: Color
    @ViewBuilder let content: () -> Content
    var body: some View {
        Group {
            if m.folded(section) {
                Button {
                    m.board.fold(section)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: section.symbol).foregroundStyle(tint)
                        Text(section.label).fontWeight(.medium)
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption)
                    }.padding(.horizontal, 11).frame(height: 31)
                        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                }
            } else {
                content()
            }
        }.contextMenu {
            if !m.board.mini && !m.editing {
                Button(m.folded(section) ? tr("Развернуть") : tr("Свернуть")) { m.board.fold(section) }
                Menu(tr("Размер")) {
                    ForEach(WidgetSize.allCases, id: \.self) { size in
                        Button(size.pick(tr("S · Компактный"), tr("M · Обычный"), tr("L · Крупный"))) {
                            m.board.sizes[section] = size
                        }
                    }
                }
                Button(m.page == 0 ? tr("На экран инструментов") : tr("На главный экран")) { m.board.swapPage(section) }
                Button(tr("Порядок виджетов…")) { m.customize(.panel) }
            }
        }
    }
}

@MainActor final class EdgeBeacon {
    private var windows = [NSPanel]()
    private var last: NSColor?
    #if QA
        var panelIDs: [ObjectIdentifier] { windows.map(ObjectIdentifier.init) }
    #endif
    func clear() {
        for window in windows { window.orderOut(nil) }
        windows.removeAll()
        last = nil
    }
    func update(_ model: Model, now: Date) {
        guard !model.privacy, !model.visible, model.board.edge else {
            clear()
            return
        }
        let urgent = model.shelf.tasks.contains { task in
            guard !task.done, let due = task.due else { return false }
            if due.hasTime && (-300...600).contains(due.date().timeIntervalSince(now)) { return true }
            let rule = task.reminder ?? .standard(for: due)
            guard let fire = task.snoozedUntil ?? rule.fireDate(for: due) else { return false }
            return (-300...600).contains(fire.timeIntervalSince(now))
        }
        let web =
            (model.shows(.web) && model.tools.endpoints.monitor && model.tools.problem)
            || (model.shows(.ssh) && model.tools.endpoints.sshMonitor && model.tools.serverProblem)
        guard urgent || web else {
            clear()
            return
        }
        let color = web ? NSColor.systemOrange : NSColor(model.appearance.panel.accent.color)
        let screens = model.preferredScreen.map { [$0] } ?? NSScreen.screens
        let frames = screens.map { screen in
            NSRect(
                x: model.modes.right ? screen.frame.maxX - 11 : screen.frame.minX, y: screen.frame.midY - 42, width: 11,
                height: 84)
        }
        guard color != last || frames != windows.map(\.frame) else { return }
        clear()
        last = color
        for rect in frames {
            let glow = NSPanel(
                contentRect: rect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            glow.backgroundColor = .clear
            glow.isOpaque = false
            glow.ignoresMouseEvents = true
            glow.hasShadow = false
            glow.hidesOnDeactivate = false
            glow.level = .floating
            glow.collectionBehavior = [.canJoinAllSpaces, .ignoresCycle, .fullScreenAuxiliary]
            glow.contentView = NSHostingView(
                rootView: Capsule().fill(Color(nsColor: color)).frame(width: 3, height: 66)
                    .shadow(color: Color(nsColor: color).opacity(0.90), radius: 4).frame(
                        width: 11, height: 84, alignment: model.modes.right ? .trailing : .leading))
            glow.orderFrontRegardless()
            windows.append(glow)
        }
    }
}

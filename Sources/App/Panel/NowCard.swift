import SwiftUI

extension View {
    func panelCard(_ color: Color = .white, inset: CGFloat = 11) -> some View {
        padding(inset).background(color.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(color.opacity(0.08)).allowsHitTesting(false))
    }
}
struct NowCard: View {
    @ObservedObject var m: Model
    @ObservedObject var tools: ToolStore
    @ObservedObject var limits: LimitStore
    let tint: Color
    var body: some View {
        TimelineView(.periodic(from: .now, by: 15)) { time in
            let show = m.showsNow
            let item = show ? choice(time.date) : nil
            VStack(spacing: m.fx.gap) {
                if let path = m.workspace.selected, !m.blocks.isEmpty {
                    ProjectBar(m: m, tools: tools, showResume: item?.action != .project(path))
                }
                if let item {
                    HStack(spacing: 8) {
                        Button {
                            perform(item.action)
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: item.symbol).font(.system(size: 17)).foregroundStyle(color(item))
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(item.detail).font(.caption.weight(.medium)).foregroundStyle(color(item))
                                        .lineLimit(
                                            1)
                                    Text(verbatim: item.title).font(.system(size: 14, weight: .semibold)).lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                }.frame(maxWidth: .infinity, alignment: .leading)
                                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                            }.padding(6)
                        }.help(item.title)
                        Menu {
                            if case .task(let id) = item.action { Button(tr("Показать задачу")) { m.revealTask(id) } }
                            if case .outage(let key) = item.action {
                                Button(tr("В задачи")) { m.issue(key) }
                            }
                            Button(tr("Скрыть до закрытия панели")) { m.skipped.insert(item.action) }
                        } label: {
                            Image(systemName: "ellipsis")
                        }.menuStyle(.borderlessButton).menuIndicator(.hidden).frame(width: 19)
                    }.panelCard(color(item), inset: 5)
                }
            }
        }
    }
    func color(_ item: NowItem) -> Color {
        if case .outage = item.action { return .orange }
        return tint
    }
    func choice(_ now: Date) -> NowItem? {
        guard !m.blocks.isEmpty else { return nil }
        var items = [NowItem]()
        if let i = m.promotedEvent(at: now) {
            let event = m.agenda[i]
            items.append(
                .init(
                    action: .meeting(event.join), title: event.title,
                    detail: event.time + " · " + (event.join == nil ? tr("Календарь") : tr("Подключиться")),
                    symbol: "video"))
        }
        if m.shows(.web), tools.endpoints.monitor {
            for host in tools.endpoints.hosts {
                guard let status = tools.sites[host], !status.up, tools.monitor.confirmed("web:" + host) else {
                    continue
                }
                let issue = ResourceCheck.web(host, status).problem ?? ""
                items.append(
                    .init(
                        action: .outage(host), title: SiteProbe.label(host),
                        detail: tr(issue) + " · " + tr("Проверить снова"), symbol: "exclamationmark.triangle"))
            }
        }
        if m.shows(.tasks), let task = NowItem.nextTask(m.currentTasks, now: now) {
            items.append(
                .init(
                    action: .task(task.id), title: task.title,
                    detail: (task.due?.label(at: now) ?? tr("Высокий")) + " · " + tr("Фокус · 25 минут"),
                    symbol: "scope"))
        }
        if m.shows(.limits), !limits.stale,
            let quota = limits.windows.first(where: { $0.remaining < 10 && ($0.reset ?? .distantFuture) > now })
        {
            let reset = quota.reset.map { tr("·  сброс ") + $0.formatted(date: .abbreviated, time: .shortened) } ?? ""
            items.append(
                .init(
                    action: .quota, title: "Codex · " + tr("Осталось %@%%", String(Int(quota.remaining))),
                    detail: quota.window + " " + reset, symbol: "gauge.with.dots.needle.50percent"))
        }
        items += m.contextItems()
        return NowItem.pick(items.filter { !m.skipped.contains($0.action) })
    }
    func perform(_ action: NowAction) {
        switch action {
        case .meeting(let url): if let url { NSWorkspace.shared.open(url) } else { m.calendarTapped() }
        case .outage(let host): tools.reload(.web, force: true, recheck: [host])
        case .task(let id): m.startFocus(id)
        case .quota: m.revealSection(.limits)
        default: m.performContext(action)
        }
    }
}
extension Model {
    var showsNow: Bool {
        nowEnabled && (page == 0 || board.mini) && highlightedResource == nil && visible && !blocks.isEmpty
    }
    func promotedEvent(at now: Date) -> Int? {
        guard showsNow, shows(.calendar) else { return nil }
        return agenda.firstIndex { $0.imminent(now) && !skipped.contains(.meeting($0.join)) }
    }
    func calendarRows(at now: Date) -> [AgendaRow] {
        guard let index = promotedEvent(at: now) else { return agenda }
        var rows = agenda
        rows.remove(at: index)
        return rows
    }
    func revealSection(_ key: SectionID) {
        drawer = nil
        switchPage(board.second.contains(key) ? 1 : 0)
        highlightedResource = key
    }
    func revealTask(_ id: UUID) {
        if let task = shelf.tasks.first(where: { $0.id == id }), !workspace.matches(task, folders: shelf.folders) {
            workspace.select(task.projectPath.flatMap { shelf.folders.contains($0) ? $0 : nil })
        }
        drawer = nil
        switchPage(board.second.contains(.tasks) ? 1 : 0)
        highlightedTask = id
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
            if self?.highlightedTask == id { self?.highlightedTask = nil }
        }
    }
}

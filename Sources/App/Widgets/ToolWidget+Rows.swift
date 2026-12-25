import SwiftUI

extension ToolWidget {
    @ViewBuilder func rows(keys: [String], limit: Int) -> some View {
        switch section {
        case .git: ForEach(keys.prefix(limit), id: \.self) { repo($0) }
        case .web: ForEach(keys.prefix(limit), id: \.self) { site($0) }
        case .ssh:
            ForEach(Self.sshRows(keys, size: size), id: \.self) { row in
                HStack(spacing: 6) {
                    ForEach(row, id: \.self) { key in
                        ssh(key).frame(minWidth: 0, maxWidth: .infinity)
                    }
                }
            }
        case .devices:
            if store.devices.isEmpty {
                Text(busy ? tr("Обновляю…") : tr("Нет подключённых устройств"))
                    .font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
            }
            ForEach(Array(store.devices.prefix(limit).enumerated()), id: \.offset) { _, item in
                device(item)
            }
        default: EmptyView()
        }
    }

    // Share the full width of each row. In compact mode finish four items as 2 + 2.
    static func sshRows(_ keys: [String], size: WidgetSize) -> [[String]] {
        var remaining = keys[...]
        var rows = [[String]]()
        while !remaining.isEmpty {
            let width = size.pick(remaining.count == 4 ? 2 : 3, 2, 1)
            rows.append(Array(remaining.prefix(width)))
            remaining = remaining.dropFirst(width)
        }
        return rows
    }

    private func indicator(_ status: SiteStatus?) -> some View {
        let color: Color
        if let status {
            if !status.up {
                color = .red
            } else if let days = status.days, days <= 7 {
                color = .orange
            } else {
                color = tint
            }
        } else {
            color = .gray
        }
        return Circle().fill(color)
            .frame(width: 7, height: 7)
    }

    private func repo(_ path: String) -> some View {
        let repo = store.repos[path]
        let name = m.projectName(path)
        let host = m.shows(.web) ? store.endpoints.links[path] : nil
        let status = host.flatMap { store.sites[$0] }
        let alias = m.workspace.projects[path]?.ssh ?? Shelf.label(path)
        let ssh = m.shows(.ssh) ? store.servers[alias] : nil
        let service: (label: String, color: Color, detail: String)? = {
            if let host {
                let kind = host.hasPrefix("pwa:") ? "PWA" : (host.hasPrefix("api.") ? "API" : tr("Сайт"))
                guard let status else { return (tr("%@ · нет данных", kind), .secondary, host) }
                let detail = tr("%@ · HTTP %@ · %@ мс", host, String(status.status), String(status.ms))
                if !status.up { return (tr("%@ · сбой", kind), .red, status.issue.map { tr($0) } ?? detail) }
                if let days = status.days, days <= 7 {
                    return (tr("TLS · %@ дн.", String(days)), .orange, tr("%@\nИстекает сертификат", detail))
                }
                return (tr("%@ доступен", kind), tint, detail)
            }
            if let ssh {
                return (
                    ssh.reachable ? tr("SSH доступен") : tr("SSH · сбой"), ssh.reachable ? tint : .red,
                    tr("Порт SSH · %@ · %@ мс", alias, String(ssh.ms))
                )
            }
            return nil
        }()
        let gitLabel = repo?.changesLabel ?? (busy ? tr("Проверка…") : tr("Нет Git"))
        let gitColor = repo.map { $0.changes == 0 ? tint : Hue.gold.color } ?? Color.secondary
        let tooltip = [
            repo.map { tr("Ветка %@", $0.branch) }, repo?.commit,
            repo.map {
                $0.changes == 0 ? tr("Рабочая папка без изменений") : tr("Ещё не в коммите · %@", $0.changesLabel)
            },
            repo?.syncLabel, repo?.syncLabel == nil ? nil : tr("По данным последнего обновления удалённой ветки"),
            service?.detail,
        ].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n")
        return Button {
            m.open(path, editor: NSEvent.modifierFlags.contains(.option))
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(name).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 0)
                    Text(gitLabel).font(.system(size: 11, weight: .medium))
                        .foregroundStyle(gitColor)
                        .fixedSize()
                    if let service {
                        Text(service.label).font(.system(size: 10.5, weight: .medium)).foregroundStyle(service.color)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(service.color.opacity(0.11), in: Capsule()).fixedSize()
                    }
                }
                if let repo {
                    if let sync = repo.syncLabel {
                        Text(sync).font(.system(size: 11)).foregroundStyle(.white.opacity(0.8))
                            .lineLimit(1).minimumScaleFactor(0.85)
                    }
                    if size == .large {
                        Text(tr("Ветка ") + repo.branch).font(.system(size: 10.5, design: .monospaced)).lineLimit(1)
                            .truncationMode(.middle)
                        if !repo.commit.isEmpty {
                            Text(repo.commit).foregroundStyle(.secondary).font(.caption).lineLimit(1)
                        }
                    }
                }
            }.font(.system(size: 12)).monospacedDigit().padding(.vertical, 3)
        }.help(tooltip).contextMenu { Button(tr("Выбрать проект")) { m.choose(path) } }
    }

    private func site(_ host: String) -> some View {
        let state = store.sites[host]
        return Button {
            if let url = SiteProbe.address(host) { NSWorkspace.shared.open(url) }
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    indicator(state)
                    Text(SiteProbe.label(host)).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 0)
                    if let s = state {
                        Text(s.issue != nil || s.status == 0 ? tr("Сбой") : String(s.status)).foregroundStyle(
                            s.up ? tint : .orange)
                        if s.status > 0 && s.issue == nil {
                            Text(tr("%@ мс", String(s.ms))).foregroundStyle(.secondary)
                        }
                        if size != .small {
                            Label(s.days.map { tr("%@ д", String($0)) } ?? "—", systemImage: "lock.fill")
                                .foregroundStyle((s.days ?? 0) <= 14 ? Color.orange : .white.opacity(0.78))
                        }
                    } else {
                        Text("…")
                    }
                }
                if let issue = state?.issue { Text(tr(issue)).font(.caption).foregroundStyle(.orange) }
                if size == .large {
                    Text(
                        state?.expiry.map {
                            tr("Сертификат до ")
                                + $0.formatted(
                                    .dateTime.day().month(.twoDigits).year().locale(Localization.shared.locale))
                        }
                            ?? tr("Срок сертификата неизвестен")
                    )
                    .font(.caption).foregroundStyle(.secondary)
                }
            }.font(.system(size: 11.5, weight: .medium)).monospacedDigit().padding(.vertical, 3)
        }.help(
            host + "\n"
                + (state?.expiry.map { tr("TLS до ") + $0.formatted(.dateTime.locale(Localization.shared.locale)) }
                    ?? tr("Проверка HTTPS")))
    }

    private func ssh(_ key: String) -> some View {
        let status = store.servers[key]
        let result = status.map { $0.reachable ? tr("%@ мс", String($0.ms)) : tr("Нет связи") } ?? (busy ? "…" : "—")
        return Button {
            do {
                try LocalTools.connect(key)
                m.hide()
            } catch { m.message = tr("Проверь профиль SSH и Terminal") }
        } label: {
            HStack(spacing: 5) {
                Circle().fill(status.map { $0.reachable ? tint : Color.red } ?? Color.gray)
                    .frame(width: 6, height: 6)
                Text(key).font(.system(size: size == .large ? 12.5 : 11.5, weight: .medium))
                    .lineLimit(1).truncationMode(.middle).minimumScaleFactor(0.9)
                if size != .small {
                    Spacer(minLength: 0)
                    Text(result).font(.system(size: size == .large ? 11.5 : 10.5, weight: .medium))
                        .monospacedDigit().foregroundStyle(
                            status?.reachable == false ? Color.red : Color.white.opacity(0.72)
                        )
                        .fixedSize()
                }
                if size == .large { Image(systemName: "arrow.up.right").font(.caption).foregroundStyle(.secondary) }
            }
            .padding(.horizontal, size.pick(5, 8, 10))
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: size.pick(24, 29, 35))
            .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 9))
        }.help("ssh " + key + " · TCP " + result)
            .accessibilityLabel("SSH " + key + ", " + result)
    }

    private func device(_ item: Accessory) -> some View {
        VStack(spacing: 3) {
            HStack(spacing: 5) {
                Image(systemName: item.symbol).foregroundStyle(tint)
                Text(item.name).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 1)
                Text(item.parts.isEmpty ? tr("Нет данных") : item.parts.joined(separator: "  "))
                    .foregroundStyle(item.parts.isEmpty ? Color.gray : tint).fixedSize()
            }.font(.system(size: size.pick(11, 12, 12.5))).monospacedDigit()
            if size == .large, let charge = item.primaryCharge {
                ProgressView(value: Double(charge), total: 100).tint(charge < 20 ? .orange : tint)
            }
        }.padding(.vertical, size.pick(0, 2, 4)).help(item.name)
    }
}

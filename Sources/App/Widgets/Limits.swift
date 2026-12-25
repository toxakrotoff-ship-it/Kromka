import SwiftUI

@MainActor final class LimitStore: ObservableObject {
    @Published private(set) var windows = [Quota]()
    @Published private(set) var loading = false
    @Published private(set) var stale = false
    @Published private(set) var updated: Date?
    private var attempt = Date.distantPast
    func refresh(manual: Bool = false) {
        let now = Date()
        let expired = windows.contains { ($0.reset ?? .distantFuture) <= now }
        guard !loading, now.timeIntervalSince(attempt) >= (manual ? 3 : expired || stale ? 60 : 300) else { return }
        attempt = now
        loading = true
        if expired { windows.removeAll { ($0.reset ?? .distantFuture) <= now } }
        Task {
            let fresh = await Task.detached(priority: .utility) { QuotaReader.read() }.value
                .filter { ($0.reset ?? .distantFuture) > Date() }
            stale = fresh.isEmpty
            if !stale {
                windows = fresh
                updated = Date()
            }
            loading = false
        }
    }
}

struct Limits: View {
    @ObservedObject var store: LimitStore
    let accent: Color
    var size: WidgetSize = .medium
    var body: some View {
        VStack(spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: "gauge.with.dots.needle.50percent").foregroundStyle(accent)
                Text("Codex / ChatGPT").fontWeight(.semibold)
                Spacer()
                if store.stale { Text(tr("Нет связи")).foregroundStyle(.orange).font(.caption) }
                if let date = store.updated {
                    Text(date, format: .dateTime.hour().minute()).font(.caption).foregroundStyle(.secondary)
                        .help(date.formatted(.dateTime.locale(Localization.shared.locale)))
                }
                Button {
                    store.refresh(manual: true)
                } label: {
                    Image(systemName: "arrow.clockwise").frame(width: 23, height: 22)
                }.disabled(store.loading).help(tr("Обновить лимит")).accessibilityLabel(tr("Обновить лимит"))
            }
            if store.windows.isEmpty {
                Text(store.loading ? tr("Проверяю остаток…") : tr("Нет данных. Проверь вход в Codex CLI."))
                    .frame(maxWidth: .infinity, alignment: .leading).foregroundStyle(.secondary).font(.caption)
            }
            ForEach(store.windows) { row in
                let color: Color =
                    store.stale ? .secondary : row.remaining < 10 ? .red : row.remaining < 25 ? .orange : accent
                HStack(spacing: 5) {
                    Text(row.window)
                    if size != .small, let reset = row.reset {
                        Text(
                            tr("·  сброс ")
                                + reset.formatted(
                                    .dateTime.day().month(.abbreviated).hour().minute().locale(
                                        Localization.shared.locale))
                        )
                        .foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Text(
                        tr(
                            "Осталось %@%%",
                            row.remaining.formatted(
                                .number.precision(.fractionLength(0...1)).locale(Localization.shared.locale)))
                    )
                    .foregroundStyle(color).fontWeight(.semibold)
                }.font(.system(size: 11.5)).minimumScaleFactor(0.85)
                GeometryReader { g in
                    Capsule().fill(.white.opacity(0.13))
                    Capsule().fill(color).frame(width: g.size.width * row.remaining / 100)
                }.frame(height: size.pick(3, 5, 9))
            }
        }.padding(.horizontal, 12).padding(.vertical, size.pick(5, 9, 15))
            .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 14))
            .help(tr("Лимиты аккаунта ChatGPT из Codex CLI. Время справа — последняя проверка."))
    }
}

import SwiftUI

struct TimeBar: View {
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
            } else {
                track(at: info.timestamp)
            }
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
                        if enabled && over {
                            Circle().fill(color).frame(width: 9, height: 9).offset(x: max(0, width - 4.5))
                        }
                    }.frame(height: enabled && over ? 6 : 4)
                        .frame(maxHeight: .infinity)
                        .contentShape(Rectangle())
                        .onHover { over = $0 }
                        .onTapGesture(coordinateSpace: .local) { p in
                            if enabled { seek(p.x / max(1, proxy.size.width)) }
                        }.help(enabled ? tr("Нажми для перемотки") : tr("Позиция воспроизведения"))
                }.frame(height: 16)
            }
            if let length = info.duration {
                Text((elapsed == nil ? tr("Длительность  ") : "") + MediaInfo.clock(length)).fixedSize()
            }
        }.accessibilityElement(children: .combine)
    }
}

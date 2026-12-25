import SwiftUI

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
            context.fill(
                area,
                with: .linearGradient(
                    Gradient(colors: [color.opacity(0.4), color.opacity(0.03)]),
                    startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            context.stroke(
                line, with: .color(color), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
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

    private func metric<Graph: View>(
        _ title: String, icon: String, value: String, color: Color,
        fraction: Double?, hint: String, @ViewBuilder graph: () -> Graph
    ) -> some View {
        VStack(alignment: fx.chart == .rings ? .center : .leading, spacing: 4) {
            if fx.chart == .rings && size != .small { GaugeRing(fraction: fraction, color: color, icon: icon) }
            HStack(spacing: 4) {
                if fx.chart == .plot { Image(systemName: icon).foregroundStyle(color) }
                Text(title).foregroundStyle(.white.opacity(0.78))
            }.font(.system(size: 11, weight: .medium)).lineLimit(1)
            Text(value).font(.system(size: size.pick(14, 16, 18), weight: .semibold, design: .rounded))
                .monospacedDigit().foregroundStyle(color)
            if fx.chart == .plot && size != .small {
                graph().frame(height: size == .large ? 39 : 23).accessibilityHidden(true)
            }
        }.frame(maxWidth: .infinity, alignment: fx.chart == .rings ? .center : .leading)
            .contentShape(Rectangle()).help(fx.hints ? hint : "")
    }

    var body: some View {
        let s = metrics.value
        let cpu = s.cpu.map { Double($0) / 100 }
        let ram = s.ram.map { $0 * 1_073_741_824 / Double(ProcessInfo.processInfo.physicalMemory) }
        let a = tone(cpu, mint)
        let b = tone(ram, Color.lilac)
        let c = tone(s.availableRatio.map { 1 - $0 }, Hue.sky.color)
        let history = s.history.readings
        let cpuPeak = history.map(\.cpu).max().map { String(Int($0)) + "%" } ?? "…"
        let ramPeak =
            history.map(\.ram).max().map {
                tr("%@ ГБ", $0.formatted(.number.precision(.fractionLength(1)).locale(Localization.shared.locale)))
            } ?? "…"
        return Button(action: open) {
            VStack(spacing: 9) {
                HStack(spacing: 14) {
                    metric(
                        "CPU", icon: "cpu", value: s.cpu.map { "\($0) %" } ?? "…", color: a, fraction: cpu,
                        hint: tr("Пик CPU за минуту — ") + cpuPeak
                    ) {
                        Trend(history: s.history, color: a, memory: false)
                    }
                    metric(
                        tr("Память"), icon: "memorychip",
                        value: s.ram.map {
                            tr(
                                "%@ ГБ",
                                $0.formatted(.number.precision(.fractionLength(1)).locale(Localization.shared.locale)))
                        } ?? "…",
                        color: b,
                        fraction: ram, hint: tr("Пик занятой памяти за минуту ≈ ") + ramPeak
                    ) {
                        Trend(history: s.history, color: b, memory: true)
                    }
                    metric(
                        tr("Свободно"), icon: "internaldrive", value: s.free.map { tr("%@ ГБ", String($0)) } ?? "…",
                        color: c,
                        fraction: s.availableRatio,
                        hint: s.availableRatio.map { tr("На диске свободно %@ %%", String(Int(($0 * 100).rounded()))) }
                            ?? tr("Нет данных")
                    ) {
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
                    BatteryLine(
                        state: battery, tint: tone(1 - Double(battery.percent) / 100, mint),
                        pulse: live && fx.chargePulse)
                }
            }.padding(.horizontal, 10).padding(.vertical, 9).background(
                .white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14))
        }.accessibilityLabel(tr("Открыть Мониторинг системы"))
    }
}

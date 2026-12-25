import SwiftUI

extension Theme {
    var colors: [Color] {
        switch self {
        case .graphite: return [Color(white: 0.19), Color(white: 0.055)]
        case .aurora: return [Color(red: 0.11, green: 0.29, blue: 0.34), Color(red: 0.095, green: 0.055, blue: 0.21)]
        case .midnight: return [Color(red: 0.17, green: 0.12, blue: 0.4), Color(red: 0.01, green: 0.04, blue: 0.115)]
        case .frost: return [Color(red: 0.22, green: 0.41, blue: 0.55), Color(red: 0.045, green: 0.14, blue: 0.22)]
        case .sunset: return [Color(red: 0.5, green: 0.19, blue: 0.1), Color(red: 0.2, green: 0.04, blue: 0.19)]
        }
    }
}

extension Artwork {
    var tint: Color { Color(red: rgb[0], green: rgb[1], blue: rgb[2]) }
    var cover: Image { Image(decorative: image, scale: 1).resizable() }
}

struct Magnify: ViewModifier {
    let enabled: Bool
    @State private var hover = false
    func body(content: Content) -> some View {
        content.scaleEffect(enabled && hover ? 1.17 : 1)
            .offset(y: enabled && hover ? -2 : 0)
            .animation(enabled ? .spring(duration: 0.24, bounce: 0.32) : nil, value: hover)
            .onHover { hover = $0 }
    }
}

struct Equalizer: View {
    let tint: Color
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 16.0)) { timeline in
            Canvas { ctx, size in
                let t = timeline.date.timeIntervalSinceReferenceDate
                for i in 0..<5 {
                    let f = sin(t * (6 + Double(i) * 0.72) + Double(i) * 1.2)
                    let h = 3 + (size.height - 3) * (1 + f) / 2
                    let rect = CGRect(x: Double(i) * 3.6, y: (size.height - h) / 2, width: 2.25, height: h)
                    ctx.fill(Path(roundedRect: rect, cornerRadius: 1.1), with: .color(tint))
                }
            }
        }.frame(width: 17, height: 13).accessibilityHidden(true)
    }
}

struct TrackTitle: View {
    let value: String
    let marquee: Bool
    @State private var hover = false
    @State private var start = Date()
    var body: some View {
        Text(verbatim: value).lineLimit(3).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .opacity(hover ? 0 : 1)
            .overlay {
                if hover {
                    GeometryReader { proxy in
                        let width = (value as NSString).size(withAttributes: [
                            .font: NSFont.systemFont(ofSize: 14, weight: .semibold)
                        ]).width
                        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { frame in
                            let distance = max(0, width - proxy.size.width + 4)
                            let cycle = distance / 34 + 2
                            let phase = frame.date.timeIntervalSince(start).truncatingRemainder(dividingBy: cycle)
                            Text(verbatim: value).lineLimit(1).fixedSize()
                                .offset(x: -min(distance, max(0, phase - 0.6) * 34))
                                .frame(height: proxy.size.height)
                        }
                    }.clipped().allowsHitTesting(false)
                }
            }.font(.system(size: 14, weight: .semibold))
            .contentShape(Rectangle())
            .onHover { inside in
                start = Date()
                hover = inside && marquee && value.count > 24
            }
            .onChange(of: marquee) { _, enabled in if !enabled { hover = false } }
            .help(value)
    }
}

struct GlassMotion: ViewModifier {
    let enabled: Bool
    let strength: Double
    let tint: Color
    let radius: CGFloat
    @State private var point: CGPoint?
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content.overlay {
            ZStack {
                if strength > 0 {
                    shape.strokeBorder(tint.opacity(strength * 0.82), lineWidth: 1.25)
                        .shadow(color: tint.opacity(strength), radius: 7)
                }
                if enabled, let point {
                    Circle().fill(
                        RadialGradient(
                            colors: [.white.opacity(0.115), .clear], center: .center, startRadius: 0, endRadius: 125)
                    )
                    .frame(width: 250, height: 250).position(point)
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(shape).allowsHitTesting(false)
        }.onContinuousHover { phase in
            guard enabled else { return }
            switch phase {
            case .active(let p): point = p
            case .ended: point = nil
            }
        }.onChange(of: enabled) { _, _ in point = nil }
    }
}

struct EffectControls: View {
    @Binding var fx: Effects
    @Binding var accent: Hue
    let live: Bool
    let metrics: Metrics
    @State private var page = 0
    @Environment(\.accessibilityReduceMotion) private var reduce
    private var tint: Color { accent.color }
    private func option(_ name: String, _ flag: Binding<Bool>) -> some View {
        Toggle(isOn: flag) {
            HStack {
                Text(name)
                Spacer()
            }
        }
        .toggleStyle(.switch).controlSize(.small).tint(tint).frame(height: 26)
    }
    private func slider(_ title: String, _ value: Binding<Double>, _ limits: ClosedRange<Double>, _ unit: String)
        -> some View
    {
        HStack {
            Text(title).frame(width: 104, alignment: .leading)
            Slider(value: value, in: limits, step: unit == "%" ? 0.05 : 1).tint(tint).accessibilityLabel(title)
            Text(String(Int((value.wrappedValue * (unit == "%" ? 100 : 1)).rounded())) + unit)
                .monospacedDigit().foregroundStyle(.secondary).frame(width: 49, alignment: .trailing)
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 4) {
                ForEach(Theme.allCases, id: \.self) { theme in
                    Button {
                        fx.theme = theme
                        accent = theme.accent
                    } label: {
                        VStack(spacing: 5) {
                            RoundedRectangle(cornerRadius: 10).fill(
                                LinearGradient(colors: theme.colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                            )
                            .frame(height: 33)
                            .overlay(
                                RoundedRectangle(cornerRadius: 10).strokeBorder(
                                    fx.theme == theme ? tint : .white.opacity(0.15), lineWidth: 1.5)
                            )
                            .overlay { if fx.theme == theme { Image(systemName: "checkmark").fontWeight(.bold) } }
                            Text(theme.rawValue).font(.system(size: 10.5, weight: .medium))
                        }.frame(maxWidth: .infinity)
                    }
                }
            }
            HStack(spacing: 2) {
                ForEach(Array([tr("Стекло"), tr("Движение"), tr("Плеер"), "Mac"].enumerated()), id: \.offset) {
                    index, name in
                    Button {
                        page = index
                    } label: {
                        Text(name).font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(index == page ? tint : .white.opacity(0.7))
                            .frame(maxWidth: .infinity, minHeight: 30)
                            .background(
                                index == page ? tint.opacity(0.15) : .clear, in: RoundedRectangle(cornerRadius: 9))
                    }
                }
            }.padding(2).background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 11))
            if reduce { Text(tr("В macOS включено уменьшение движения")).font(.caption).foregroundStyle(.secondary) }
            if page == 0 {
                option(tr("Блик за курсором"), $fx.shine)
                option(tr("Фон в цвет обложки"), $fx.artTint)
                slider(tr("Подсветка"), $fx.glow, 0...1, "%")
                slider(tr("Скругление"), $fx.radius, 12...36, tr(" пт"))
                slider(tr("Интервалы"), $fx.gap, 5...18, tr(" пт"))
            } else if page == 1 {
                option(tr("Увеличение иконок"), $fx.zoom)
                option(tr("Пружина при открытии"), $fx.spring)
                option(tr("Плавная высота"), $fx.resize)
                option(tr("Отметка выполненных задач"), $fx.complete)
                option(tr("Перелистывание цифр"), $fx.digits)
                HStack(spacing: 8) {
                    ForEach(["folder.fill", "paperplane.fill", "terminal.fill", "music.note"], id: \.self) { icon in
                        Image(systemName: icon)
                            .font(.system(size: 17, weight: .medium))
                            .frame(maxWidth: .infinity).frame(height: 42)
                            .contentShape(Rectangle())
                            .modifier(Magnify(enabled: live && !reduce && fx.zoom))
                            .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    }
                }.foregroundStyle(tint)
            } else if page == 2 {
                Button {
                    Model.accessibilitySettings()
                } label: {
                    Label(tr("Открыть универсальный доступ"), systemImage: "arrow.up.forward.app")
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(tint).frame(height: 27)
                }
                option(tr("Обложка или превью"), $fx.cover)
                option(tr("Размытый фон плеера"), $fx.blur)
                option(tr("Эквалайзер"), $fx.equalizer)
                option(tr("Перемотка по клику"), $fx.seek)
                option(tr("Плавная смена трека"), $fx.dissolve)
                option(tr("Бегущая строка при наведении"), $fx.marquee)
                HStack(spacing: 10) {
                    if fx.cover {
                        Image(systemName: "music.note").frame(width: 34, height: 34).background(
                            tint.opacity(0.22), in: RoundedRectangle(cornerRadius: 9))
                    }
                    TrackTitle(
                        value: tr("Кромка  ·  Предпросмотр длинного названия трека"),
                        marquee: live && !reduce && fx.marquee
                    )
                    if fx.equalizer && live && !reduce { Equalizer(tint: tint) }
                }.padding(10).background(tint.opacity(fx.blur ? 0.16 : 0.04), in: RoundedRectangle(cornerRadius: 12))
            } else {
                Picker(tr("Вид"), selection: $fx.chart) {
                    ForEach(ChartMode.allCases, id: \.self) { Text(tr($0.rawValue)).tag($0) }
                }.pickerStyle(.segmented)
                Footer(metrics: metrics, mint: tint, fx: fx, live: live && !reduce, open: {})
                    .allowsHitTesting(false)
                option(tr("Цвет по нагрузке"), $fx.warnings)
                option(tr("Подсказки на графиках"), $fx.hints)
                option(tr("Заряд батареи"), $fx.battery)
                option(tr("Анимация зарядки"), $fx.chargePulse).disabled(!fx.battery)
            }
        }.padding(.horizontal, 3)
    }
}

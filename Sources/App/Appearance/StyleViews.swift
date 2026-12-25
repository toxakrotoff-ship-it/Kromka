import SwiftUI

extension Color {
    static let lilac = Color(red: 0.75, green: 0.71, blue: 1)
}

extension Hue {
    var color: Color {
        switch self {
        case .white: return .white
        case .mint: return Color(red: 0.42, green: 0.94, blue: 0.8)
        case .sky: return Color(red: 0.48, green: 0.8, blue: 1)
        case .violet: return Color(red: 0.76, green: 0.68, blue: 1)
        case .pink: return Color(red: 1, green: 0.63, blue: 0.81)
        case .peach: return Color(red: 1, green: 0.69, blue: 0.48)
        case .gold: return Color(red: 1, green: 0.85, blue: 0.45)
        }
    }
}

struct ClockDisplay: View {
    let style: ClockStyle
    let visible: Bool
    let flip: Bool

    var body: some View {
        Group {
            if !visible {
                clock(Date())
            } else if style.seconds {
                TimelineView(.periodic(from: Date(timeIntervalSince1970: floor(Date().timeIntervalSince1970)), by: 1)) {
                    clock($0.date)
                }
            } else {
                TimelineView(.everyMinute) { clock($0.date) }
            }
        }.lineLimit(1)
    }

    @ViewBuilder private func clock(_ now: Date) -> some View {
        let time = style.time(now)
        let size = CGFloat(style.size.rawValue)
        let digits = HStack(alignment: .center, spacing: 4) {
            ClockNumerals(face: style.face, text: time.digits, size: size, flip: flip)
            if style.twelve { Text(time.period).font(.system(size: 10, weight: .bold)) }
        }.foregroundStyle(style.ink.color)
        if style.dateLook == .hidden {
            digits
        } else if style.side == .below {
            VStack(alignment: .leading, spacing: 5) {
                digits
                date(now, inline: true)
            }
        } else {
            HStack(spacing: style.seconds ? 8 : 12) {
                if style.side == .left { date(now, inline: false) }
                digits
                if style.side == .right { date(now, inline: false) }
            }
        }
    }

    private func date(_ now: Date, inline: Bool) -> some View {
        let options = style.dateStyle
        return DateLabel(
            now: now, format: style.dateLook, inline: inline, face: options.face,
            size: CGFloat(options.size.rawValue), tint: (options.match ? style.ink : options.ink).color
        )
        .frame(maxWidth: inline ? nil : (style.seconds ? 111 : 141), alignment: .leading)
        .fixedSize(horizontal: true, vertical: true).layoutPriority(1)
    }
}

struct StyleEditor: View {
    @Binding var language: AppLanguage
    @Binding var look: Appearance
    @Binding var board: Board
    @Binding var fx: Effects
    let live: Bool
    let metrics: Metrics
    let tab: StyleTab
    let select: (StyleTab) -> Void
    @Environment(\.accessibilityReduceTransparency) private var opaque
    private var accent: Color { look.panel.accent.color }

    private func segments<T: Hashable, Content: View>(
        _ values: [T], current: T, @ViewBuilder label: @escaping (T) -> Content,
        choose: @escaping (T) -> Void
    ) -> some View {
        HStack(spacing: 3) {
            ForEach(values, id: \.self) { value in
                Button {
                    choose(value)
                } label: {
                    label(value).lineLimit(1).minimumScaleFactor(0.84)
                        .font(.system(size: 12, weight: current == value ? .semibold : .medium))
                        .foregroundStyle(current == value ? Color.black.opacity(0.85) : .white.opacity(0.86))
                        .frame(maxWidth: .infinity).frame(height: 28)
                        .background(
                            current == value ? accent.opacity(0.94) : .clear, in: RoundedRectangle(cornerRadius: 8))
                }.accessibilityAddTraits(current == value ? .isSelected : [])
            }
        }.padding(3).background(.white.opacity(0.065), in: RoundedRectangle(cornerRadius: 11))
    }

    private func choice<T: Hashable>(
        _ label: String, _ values: [T], _ binding: Binding<T>,
        title: @escaping (T) -> String
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).fontWeight(.medium)
            segments(values, current: binding.wrappedValue, label: { Text(title($0)) }) { binding.wrappedValue = $0 }
        }
    }

    private func palette(_ label: String, _ binding: Binding<Hue>) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text(label).fontWeight(.medium)
                Spacer()
                Text(tr(binding.wrappedValue.rawValue)).font(.caption).foregroundStyle(.secondary)
            }
            HStack(spacing: 4) {
                ForEach(Hue.allCases, id: \.self) { hue in
                    let selected = binding.wrappedValue == hue
                    Button {
                        binding.wrappedValue = hue
                    } label: {
                        Circle().fill(hue.color).frame(width: 24, height: 24)
                            .overlay {
                                if selected {
                                    Image(systemName: "checkmark").font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(.black)
                                }
                            }
                            .padding(3).overlay(Circle().strokeBorder(selected ? hue.color : .clear, lineWidth: 1))
                            .frame(maxWidth: .infinity, minHeight: 32)
                    }.help(tr(hue.rawValue)).accessibilityLabel(tr(hue.rawValue))
                        .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
    }

    private var clock: some View {
        Group {
            HStack(alignment: .bottom, spacing: 16) {
                choice(tr("Формат"), [false, true], $look.clock.twelve) { $0 ? tr("12 ч") : tr("24 ч") }
                Toggle(tr("Секунды"), isOn: $look.clock.seconds).toggleStyle(.switch).controlSize(.small)
                    .frame(height: 34).tint(accent)
            }
            choice(tr("Размер"), ClockSize.allCases, $look.clock.size) { String($0.rawValue) + tr(" пт") }
            VStack(alignment: .leading, spacing: 7) {
                Text(tr("Шрифт")).fontWeight(.medium)
                ForEach(0..<2, id: \.self) { row in
                    HStack(spacing: 6) {
                        ForEach(ClockFace.allCases.dropFirst(row * 4).prefix(4), id: \.self) { face in
                            sample(
                                tr(face.rawValue), selected: look.clock.face == face, choose: { look.clock.face = face }
                            ) {
                                ClockNumerals(face: face, text: "08:24", size: 18)
                                    .frame(height: 25).foregroundStyle(look.clock.ink.color)
                            }
                        }
                    }
                }
            }
            palette(tr("Цвет часов"), $look.clock.ink)
        }
    }

    private func sample<Preview: View>(
        _ name: String, selected: Bool, choose: @escaping () -> Void,
        @ViewBuilder preview: () -> Preview
    ) -> some View {
        Button(action: choose) {
            VStack(spacing: 4) {
                preview()
                Text(name).font(.system(size: 10.5, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
                    .foregroundStyle(selected ? accent : Color.white.opacity(0.77))
            }.padding(.vertical, 7).frame(maxWidth: .infinity)
                .background(
                    selected ? accent.opacity(0.14) : .white.opacity(0.06), in: RoundedRectangle(cornerRadius: 11)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 11).strokeBorder(
                        selected ? accent : .white.opacity(0.08), lineWidth: selected ? 1.4 : 0.6))
        }.accessibilityLabel(name).accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var dateControls: some View {
        let options = look.clock.dateStyle
        let tint = (options.match ? look.clock.ink : options.ink).color
        let now = Date()
        return Group {
            choice(tr("Формат даты"), DateLook.allCases, $look.clock.dateLook) { tr($0.rawValue) }
            if look.clock.dateLook != .hidden {
                VStack(alignment: .leading, spacing: 7) {
                    Text(tr("Стиль")).fontWeight(.medium)
                    ForEach(0..<2, id: \.self) { row in
                        HStack(spacing: 7) {
                            ForEach(DateFace.allCases.dropFirst(row * 2).prefix(2), id: \.self) { face in
                                sample(
                                    tr(face.rawValue), selected: options.face == face,
                                    choose: { look.clock.dateStyle.face = face }
                                ) {
                                    DateLabel(
                                        now: now, format: look.clock.dateLook, inline: false,
                                        face: face, size: 13, tint: tint
                                    ).frame(height: 36)
                                }
                            }
                        }
                    }
                }
                choice(tr("Расположение"), DateSide.allCases, $look.clock.side) { tr($0.rawValue) }
                choice(tr("Размер"), DateSize.allCases, $look.clock.dateStyle.size) { String($0.rawValue) + tr(" пт") }
                Toggle(tr("В цвет часов"), isOn: $look.clock.dateStyle.match)
                    .toggleStyle(.switch).controlSize(.small).tint(accent).frame(
                        maxWidth: .infinity, alignment: .leading)
                if !options.match { palette(tr("Цвет даты"), $look.clock.dateStyle.ink) }
            }
        }
    }

    private var panel: some View {
        Group {
            choice(tr("Язык"), AppLanguage.allCases, $language) { $0.title }
            palette(tr("Акцент"), $look.panel.accent)
            choice(tr("Стекло"), GlassStyle.allCases, $look.panel.glass) { tr($0.rawValue) }.disabled(opaque)
            if opaque { Text(tr("В macOS включено снижение прозрачности")).font(.caption).foregroundStyle(.secondary) }
            BoardSetup(board: $board, panel: $look.panel, accent: accent)
            AmbientSettings(board: $board, tint: accent)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            segments(StyleTab.allCases, current: tab, label: { Text(tr($0.rawValue)) }, choose: select)
            if tab == .clock {
                clock
            } else if tab == .date {
                dateControls
            } else if tab == .panel {
                panel
            } else {
                EffectControls(fx: $fx, accent: $look.panel.accent, live: live, metrics: metrics)
            }
            Button {
                if tab == .clock {
                    look.clock.resetClock()
                } else if tab == .date {
                    look.clock.resetDate()
                } else if tab == .panel {
                    look.panel = PanelStyle()
                    board = Board()
                } else {
                    fx = Effects()
                }
            } label: {
                Label(
                    tab == .clock
                        ? tr("Сбросить настройки часов")
                        : tab == .date
                            ? tr("Сбросить настройки даты")
                            : tab == .panel ? tr("Сбросить настройки панели") : tr("Сбросить эффекты"),
                    systemImage: "arrow.counterclockwise"
                )
                .font(.system(size: 12)).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 30)
            }
        }.padding(.vertical, 3)
    }
}

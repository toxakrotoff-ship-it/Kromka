import SwiftUI

struct DeadlineButton: View {
    @ObservedObject var model: Model
    let id: UUID
    let due: Deadline?
    let reminder: Reminder?
    var snoozedUntil: Date?
    var done = false
    let tint: Color
    var saved: () -> Void = {}

    private var open: Binding<Bool> {
        Binding(
            get: { model.scheduling == id },
            set: { value in
                if value { model.scheduling = id } else if model.scheduling == id { model.scheduling = nil }
            })
    }
    var body: some View {
        Button {
            open.wrappedValue.toggle()
        } label: {
            if let due {
                if model.visible {
                    TimelineView(.everyMinute) { chip(due, now: $0.date) }
                } else {
                    chip(due, now: Date())
                }
            } else {
                Image(systemName: "calendar.badge.plus").font(.system(size: 13))
                    .frame(width: 28, height: 28).foregroundStyle(.white.opacity(0.6))
            }
        }
        .help(due == nil ? tr("Указать срок") : tr("Изменить или убрать срок"))
        .accessibilityLabel(due.map { tr("Срок ") + $0.label(at: Date()) } ?? tr("Указать срок"))
        .popover(isPresented: open, arrowEdge: .trailing) {
            DeadlineEditor(
                original: due, reminder: reminder, snoozedUntil: snoozedUntil, tint: tint, alerts: model.alerts
            ) { value, rule in
                open.wrappedValue = false
                model.setDeadline(id: id, due: value, reminder: rule)
                saved()
            } cancel: {
                open.wrappedValue = false
            }
        }
    }

    private func chip(_ due: Deadline, now: Date) -> some View {
        let late = !done && due.late(at: now)
        let color = done ? Color.white.opacity(0.55) : late ? Color(red: 1, green: 0.52, blue: 0.49) : tint
        return HStack(spacing: 3) {
            if !done, let snoozedUntil, snoozedUntil > now {
                Image(systemName: "clock.arrow.circlepath")
            } else if late {
                Image(systemName: "exclamationmark.circle.fill")
            } else if !done, let fire = (reminder ?? .standard(for: due)).fireDate(for: due), fire > now {
                Image(systemName: "bell.fill").font(.system(size: 9))
            }
            Text(due.label(at: now)).monospacedDigit().lineLimit(1)
        }.font(.system(size: 11, weight: .semibold)).foregroundStyle(color)
            .padding(.horizontal, 7).frame(height: 21).background(color.opacity(0.12), in: Capsule())
            .frame(minHeight: 28).fixedSize()
    }
}

private struct DeadlineEditor: View {
    let original: Deadline?
    let originalRule: Reminder?
    let snoozedUntil: Date?
    let tint: Color
    @ObservedObject var alerts: TaskAlerts
    let save: (Deadline?, Reminder?) -> Void
    @State private var enabled: Bool
    @State private var lead: Int
    @State private var custom: Bool
    @State private var alarm: Date
    @State private var editedAlarm: Bool
    private static let presets = [0, 5, 15, 60]
    let cancel: () -> Void
    @State private var day: Date
    @State private var month: Date
    @State private var time: Date
    @State private var timed: Bool
    private let calendar = Calendar.autoupdatingCurrent

    init(
        original: Deadline?, reminder: Reminder?, snoozedUntil: Date?, tint: Color, alerts: TaskAlerts,
        save: @escaping (Deadline?, Reminder?) -> Void, cancel: @escaping () -> Void
    ) {
        self.alerts = alerts
        self.originalRule = original.map { reminder ?? .standard(for: $0) }
        self.snoozedUntil = snoozedUntil
        _enabled = State(initialValue: reminder != .off)
        let minutes: Int
        if case .before(let value) = reminder { minutes = value } else { minutes = 0 }
        _lead = State(initialValue: minutes)
        _custom = State(initialValue: !Self.presets.contains(minutes))
        let hasDay = original?.hasTime == false
        let current = original.flatMap { (reminder ?? .standard(for: $0)).fireDate(for: $0) }
        _alarm = State(
            initialValue: hasDay ? current ?? Self.suggest(Date()) : Self.suggest(original?.date() ?? Date()))
        _editedAlarm = State(initialValue: hasDay && current != nil)
        self.original = original
        self.tint = tint
        self.save = save
        self.cancel = cancel
        let next = Calendar.current.dateInterval(of: .hour, for: Date())?.end ?? Date()
        let start = original?.date() ?? Date()
        _day = State(initialValue: start)
        _month = State(initialValue: start)
        _time = State(initialValue: original?.hasTime == true ? start : next)
        _timed = State(initialValue: original?.hasTime == true)
    }

    private static func suggest(_ day: Date) -> Date {
        let calendar = Calendar.current
        let now = Date()
        let hour = calendar.isDate(day, inSameDayAs: now) ? max(9, calendar.component(.hour, from: now) + 1) : 9
        return calendar.date(bySettingHour: min(hour, 23), minute: hour == 24 ? 59 : 0, second: 0, of: day) ?? day
    }

    private var rule: Reminder {
        guard enabled else { return .off }
        if timed { return .before(lead) }
        return .at(calendar.component(.hour, from: alarm) * 60 + calendar.component(.minute, from: alarm))
    }

    private var monthGrid: some View {
        let first = calendar.dateInterval(of: .month, for: month)!.start
        let offset = (calendar.component(.weekday, from: first) + 5) % 7
        let length = calendar.range(of: .day, in: .month, for: first)!.count
        let locale = Localization.shared.locale
        let formatter = DateFormatter()
        formatter.locale = locale
        let names = formatter.shortStandaloneWeekdaySymbols!
        let weekdays = (1...7).map { names[$0 % 7].capitalized(with: locale) }
        let title = first.formatted(.dateTime.month(.wide).year().locale(locale)).capitalized(with: locale)
        return VStack(spacing: 3) {
            HStack {
                monthArrow(-1)
                Spacer()
                Text(title).font(.system(size: 13, weight: .semibold))
                Spacer()
                monthArrow(1)
            }
            HStack(spacing: 0) {
                ForEach(weekdays, id: \.self) { name in
                    Text(name).font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }.frame(height: 19)
            ForEach(0..<6, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { column in
                        let index = row * 7 + column - offset
                        if index >= 0 && index < length {
                            dayButton(calendar.date(byAdding: .day, value: index, to: first)!)
                        } else {
                            Color.clear.frame(maxWidth: .infinity, minHeight: 26)
                        }
                    }
                }.frame(height: 26)
            }
        }
    }

    private func monthArrow(_ step: Int) -> some View {
        Button {
            month = calendar.date(byAdding: .month, value: step, to: month) ?? month
        } label: {
            Image(systemName: step < 0 ? "chevron.left" : "chevron.right")
                .frame(width: 30, height: 26).contentShape(Rectangle())
        }.accessibilityLabel(step < 0 ? tr("Предыдущий месяц") : tr("Следующий месяц"))
    }

    private func dayButton(_ date: Date) -> some View {
        let selected = calendar.isDate(day, inSameDayAs: date)
        let today = calendar.isDateInToday(date)
        return Button {
            day = date
        } label: {
            Text(String(calendar.component(.day, from: date)))
                .font(.system(size: 13, weight: selected || today ? .bold : .medium, design: .rounded))
                .foregroundStyle(selected ? Color.black : today ? tint : .white)
                .frame(width: 26, height: 26)
                .background(selected ? tint : .clear, in: Circle())
                .overlay { if today && !selected { Circle().strokeBorder(tint.opacity(0.65)) } }
                .frame(maxWidth: .infinity).contentShape(Rectangle())
        }.accessibilityLabel(Text(date, style: .date)).accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var reminderControls: some View {
        VStack(spacing: 7) {
            HStack(spacing: 4) {
                Toggle(tr("Напомнить"), isOn: $enabled).toggleStyle(.switch).controlSize(.small)
                Spacer(minLength: 0)
                if enabled && timed {
                    Menu {
                        ForEach(Self.presets, id: \.self) { minutes in
                            Button(Reminder.intervalLabel(minutes)) {
                                custom = false
                                lead = minutes
                            }
                        }
                        Button(tr("Своё…")) {
                            custom = true
                            if lead == 0 { lead = 10 }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(custom ? tr("Своё") : Reminder.intervalLabel(lead))
                            Image(systemName: "chevron.down").font(.caption2)
                        }.font(.system(size: 12, weight: .semibold)).foregroundStyle(tint)
                            .padding(.horizontal, 8).frame(height: 25).background(tint.opacity(0.12), in: Capsule())
                    }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                } else if enabled {
                    DatePicker(
                        tr("Когда напомнить"),
                        selection: Binding(
                            get: { alarm },
                            set: {
                                alarm = $0
                                editedAlarm = true
                            }),
                        displayedComponents: .hourAndMinute
                    ).datePickerStyle(.stepperField).labelsHidden().fixedSize()
                }
            }.frame(height: 28)
            if timed && enabled && custom {
                HStack(spacing: 6) {
                    Text(tr("За"))
                    Picker(
                        tr("Количество часов"),
                        selection: Binding(get: { lead / 60 }, set: { lead = $0 * 60 + lead % 60 })
                    ) {
                        ForEach(0...48, id: \.self) { Text(String($0)).tag($0) }
                    }.labelsHidden().frame(width: 62)
                        .padding(.vertical, 3).background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 7))
                    Text(tr("ч"))
                    Picker(tr("Минуты"), selection: Binding(get: { lead % 60 }, set: { lead = lead / 60 * 60 + $0 })) {
                        ForEach(0..<60, id: \.self) { Text(String($0)).tag($0) }
                    }.labelsHidden().frame(width: 62)
                        .padding(.vertical, 3).background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 7))
                    Text(tr("мин"))
                }.controlSize(.small)
            }
            if enabled {
                if alerts.state == .blocked {
                    Button(tr("Разрешить уведомления в macOS ↗")) { alerts.manage() }
                        .font(.caption).foregroundStyle(.orange)
                } else if let snoozedUntil, original == selection, originalRule == rule, snoozedUntil > Date() {
                    Label(
                        tr("Повтор · ") + Deadline.timed(snoozedUntil).label(at: Date()),
                        systemImage: "clock.arrow.circlepath"
                    )
                    .font(.system(size: 11, weight: .medium)).monospacedDigit().foregroundStyle(tint)
                } else if let fire = rule.fireDate(for: selection) {
                    if fire <= Date() {
                        Text(tr("Время напоминания уже прошло")).font(.caption).foregroundStyle(.orange)
                    } else {
                        Label(Deadline.timed(fire).label(at: Date()), systemImage: "bell.fill")
                            .font(.system(size: 11, weight: .medium)).monospacedDigit().foregroundStyle(tint)
                    }
                }
            }
        }.onChange(of: day) { _, date in
            if !editedAlarm { alarm = Self.suggest(date) }
        }
    }

    private var selection: Deadline {
        let value =
            calendar.date(
                bySettingHour: calendar.component(.hour, from: time),
                minute: calendar.component(.minute, from: time), second: 0, of: day) ?? day
        return Deadline(timed ? value : day, timed: timed)
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text(tr("Срок задачи")).font(.system(size: 15, weight: .semibold))
                Spacer()
                Button(action: cancel) {
                    Image(systemName: "xmark.circle.fill").font(.title3).foregroundStyle(.secondary)
                }
                .accessibilityLabel(tr("Отмена"))
            }
            HStack(spacing: 6) {
                ForEach(0...1, id: \.self) { offset in
                    let target = calendar.date(byAdding: .day, value: offset, to: Date()) ?? Date()
                    let selected = calendar.isDate(day, inSameDayAs: target)
                    Button {
                        day = target
                        month = target
                    } label: {
                        Text(offset == 0 ? tr("Сегодня") : tr("Завтра"))
                            .frame(maxWidth: .infinity, minHeight: 27)
                            .foregroundStyle(selected ? tint : Color.white)
                            .background(
                                selected ? tint.opacity(0.18) : .white.opacity(0.08),
                                in: RoundedRectangle(cornerRadius: 8))
                    }
                }
            }
            monthGrid
            Divider()
            HStack {
                Toggle(tr("Время"), isOn: $timed).toggleStyle(.switch).controlSize(.small)
                Spacer()
                if timed {
                    DatePicker(tr("Время"), selection: $time, displayedComponents: .hourAndMinute)
                        .datePickerStyle(.stepperField).labelsHidden().fixedSize()
                } else {
                    Text(tr("Весь день")).foregroundStyle(.secondary)
                }
            }.frame(height: 28)
            reminderControls
            HStack {
                if original != nil {
                    Button(tr("Убрать срок")) { save(nil, nil) }.foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    save(selection, rule)
                } label: {
                    Text(tr("Готово")).fontWeight(.semibold).foregroundStyle(.black)
                        .padding(.horizontal, 17).frame(height: 30).background(tint, in: Capsule())
                }
            }
        }.buttonStyle(.plain).tint(tint).frame(width: 244).padding(15)
            .foregroundStyle(.white)
            .background(
                LinearGradient(
                    colors: [Color(red: 0.14, green: 0.17, blue: 0.22), Color(red: 0.07, green: 0.075, blue: 0.12)],
                    startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 14)
            )
            .environment(\.locale, Localization.shared.locale).preferredColorScheme(.dark)
    }
}

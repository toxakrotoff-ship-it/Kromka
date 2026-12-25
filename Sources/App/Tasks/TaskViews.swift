import SwiftUI

struct TaskCard: View {
    @ObservedObject var m: Model
    @Binding var task: Todo
    let size: WidgetSize
    let tint: Color
    let animate: Bool
    @State private var edit = false
    @State private var showSteps = false
    @State private var targeted = false
    private var details: TaskDetails { task.details }
    private var color: Color {
        switch details.importance {
        case .high: return .orange
        case .normal: return tint
        case .low: return .gray
        }
    }
    private var info: Bool {
        !details.tag.isEmpty || details.cycle != .never || !details.steps.isEmpty || details.importance != .normal
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 3) {
                Button {
                    withAnimation(animate && m.fx.complete ? .spring(duration: 0.3) : nil) {
                        if task.done { task.done = false } else { task.complete() }
                    }
                } label: {
                    Image(systemName: task.done ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(color).frame(width: 26, height: 27)
                        .contentTransition(animate && m.fx.complete ? .symbolEffect(.replace) : .identity)
                }.help(
                    task.done
                        ? tr("Вернуть")
                        : details.cycle == .never ? tr("Выполнить") : tr("Выполнить и перенести на следующий срок"))
                Button {
                    edit = true
                } label: {
                    Text(verbatim: task.title).strikethrough(task.done).opacity(task.done ? 0.55 : 1)
                        .font(
                            .system(
                                size: size.pick(12, 13, 14), weight: details.importance == .high ? .semibold : .regular)
                        )
                        .lineLimit(size == .small ? 1 : nil).multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, minHeight: size.pick(26, 30, 34), alignment: .leading)
                }.help(tr("Изменить · потяни для сортировки"))
                    .draggable("kromka-task:" + task.id.uuidString) { Text(task.title).lineLimit(1).padding(8) }
                    .contextMenu {
                        if !task.done { Button(tr("Фокус · 25 минут")) { m.startFocus(task.id) } }
                        Button(tr("Без привязки")) { task.projectPath = "" }
                        ForEach(m.shelf.folders, id: \.self) { path in
                            Button(m.projectName(path)) { task.projectPath = path }
                        }
                    }
                    .popover(isPresented: $edit) {
                        TaskEdit(task: task, tint: tint) { value in
                            if let index = m.shelf.tasks.firstIndex(where: { $0.id == value.id }) {
                                var current = m.shelf.tasks[index]
                                current.title = value.title
                                current.details = value.details
                                m.shelf.tasks[index] = current
                            }
                            edit = false
                        } cancel: {
                            edit = false
                        }
                    }.onChange(of: edit) { _, shown in m.modal = shown }
                    .onDisappear { if edit { m.modal = false } }
                if !task.done || task.due != nil {
                    DeadlineButton(
                        model: m, id: task.id, due: task.due, reminder: task.reminder,
                        snoozedUntil: task.snoozedUntil, done: task.done, tint: tint)
                }
                if task.done {
                    Button {
                        let id = task.id
                        m.shelf.tasks.removeAll { $0.id == id }
                    } label: {
                        Image(systemName: "trash").frame(width: 23, height: 26).foregroundStyle(.secondary)
                    }
                }
            }
            if info {
                HStack(spacing: 8) {
                    if details.importance != .normal { Image(systemName: "flag.fill").foregroundStyle(color) }
                    if !details.tag.isEmpty { Text("#" + details.tag).foregroundStyle(tint).lineLimit(1) }
                    if details.cycle != .never { Label(tr(details.cycle.rawValue), systemImage: "repeat").lineLimit(1) }
                    if !details.steps.isEmpty {
                        Button {
                            showSteps.toggle()
                        } label: {
                            Label(
                                "\(details.steps.filter(\.done).count)/\(details.steps.count)", systemImage: "checklist"
                            )
                        }
                    }
                }.font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary).padding(.leading, 30)
            }
            if (size == .large) != showSteps {
                ForEach(details.steps) { step in
                    Button {
                        if let i = details.steps.firstIndex(where: { $0.id == step.id }) {
                            task.details.steps[i].done.toggle()
                        }
                    } label: {
                        Label(step.title, systemImage: step.done ? "checkmark.square.fill" : "square")
                            .strikethrough(step.done).font(.system(size: 12)).lineLimit(2)
                            .frame(maxWidth: .infinity, minHeight: 22, alignment: .leading)
                    }.padding(.leading, 30)
                }
            }
        }.padding(.leading, 2)
            .background(
                targeted || m.highlightedTask == task.id ? tint.opacity(0.18) : .clear,
                in: RoundedRectangle(cornerRadius: 10)
            )
            .dropDestination(for: String.self) { items, _ in
                guard let item = items.first, item.hasPrefix("kromka-task:"),
                    let id = UUID(uuidString: String(item.dropFirst("kromka-task:".count)))
                else { return false }
                m.shelf.moveTask(id, to: task.id)
                return true
            } isTargeted: {
                targeted = $0
            }
    }
}

private struct TaskEdit: View {
    @State var task: Todo
    let tint: Color
    let save: (Todo) -> Void
    let cancel: () -> Void
    @State private var addition = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(tr("Задача")).font(.headline)
                Spacer()
                Button(action: cancel) { Image(systemName: "xmark.circle.fill") }
            }
            TextField(tr("Название"), text: $task.title, axis: .vertical).lineLimit(1...4)
            TextField(tr("Проект или тег"), text: $task.details.tag)
            Picker(tr("Приоритет"), selection: $task.details.importance) {
                ForEach(Importance.allCases, id: \.self) { Text(tr($0.rawValue)).tag($0) }
            }.pickerStyle(.segmented).labelsHidden()
            Picker(tr("Повтор"), selection: $task.details.cycle) {
                ForEach(Cycle.allCases, id: \.self) { Text(tr($0.rawValue)).tag($0) }
            }.disabled(task.due == nil)
            if task.due == nil {
                Text(tr("Для повтора сначала укажи срок в календаре")).font(.caption).foregroundStyle(.secondary)
            }
            Divider()
            Text(tr("Подзадачи")).fontWeight(.medium)
            if !task.details.steps.isEmpty {
                ScrollView {
                    ForEach($task.details.steps) { $step in
                        HStack {
                            Toggle("", isOn: $step.done).labelsHidden().toggleStyle(.checkbox)
                            TextField(tr("Подзадача"), text: $step.title)
                            Button {
                                let id = step.id
                                task.details.steps.removeAll { $0.id == id }
                            } label: {
                                Image(systemName: "minus.circle")
                            }
                        }
                    }
                }.frame(height: min(150, CGFloat(task.details.steps.count) * 31))
            }
            HStack {
                TextField(tr("Добавить шаг"), text: $addition).onSubmit { append() }
                Button(action: append) { Image(systemName: "plus.circle.fill") }
            }
            Button {
                append()
                task.title = task.title.trimmingCharacters(in: .whitespacesAndNewlines)
                task.details.tag = task.details.tag.trimmingCharacters(
                    in: CharacterSet(charactersIn: "# ").union(.newlines))
                task.details.steps.removeAll { $0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                save(task)
            } label: {
                Text(tr("Сохранить")).frame(maxWidth: .infinity)
            }.buttonStyle(.borderedProminent)
                .disabled(task.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }.frame(width: 278).padding(16).buttonStyle(.bordered).tint(tint).preferredColorScheme(.dark)
    }
    private func append() {
        let value = addition.trimmingCharacters(in: .whitespacesAndNewlines)
        if !value.isEmpty { task.details.steps.append(Subtask(title: value)) }
        addition = ""
    }
}

import SwiftUI
import SwiftData

struct TasksScreen: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \TaskItem.createdAt, order: .reverse) private var tasks: [TaskItem]
    @State private var showDone = false
    @State private var editing: TaskItem?
    @State private var newTask: TaskItem?
    @State private var gradeFor: Assignment?

    var body: some View {
        NavigationStack {
            List {
                Group {
                    Picker("", selection: $showDone) {
                        Text("Активные").tag(false)
                        Text("Готово").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())

                    if visible.isEmpty {
                        ContentUnavailableView(showDone ? "Пока ничего не готово" : "Задач нет",
                                               systemImage: "checklist",
                                               description: Text(showDone ? "" : "Нажми +, чтобы добавить"))
                            .listRowBackground(Color.clear)
                    }

                    ForEach(buckets, id: \.title) { bucket in
                        Section(bucket.title) {
                            ForEach(bucket.items) { task in
                                TaskRow(task: task, onToggle: { toggle(task) })
                                    .contentShape(Rectangle())
                                    .onTapGesture { editing = task }
                                    .swipeActions {
                                        Button("Удалить", role: .destructive) { context.delete(task) }
                                    }
                            }
                        }
                    }
                }
                .listRowBackground(Theme.card)
            }
            .screenBackground()
            .navigationTitle("Задачи")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        let t = TaskItem()
                        context.insert(t)
                        newTask = t
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(item: $editing) { TaskEditor(task: $0, isNew: false) }
            .sheet(item: $newTask) { TaskEditor(task: $0, isNew: true) }
            .sheet(item: $gradeFor) { AssignmentSheet(assignment: $0) }
        }
    }

    private var visible: [TaskItem] {
        tasks.filter { $0.isDone == showDone }
    }

    private struct Bucket {
        let title: String
        let items: [TaskItem]
    }

    private var buckets: [Bucket] {
        let items = visible
        if showDone { return items.isEmpty ? [] : [Bucket(title: "Готово", items: items)] }
        let cal = Calendar.ru
        let today = cal.startOfDay(for: .now)
        let tomorrow = cal.date(byAdding: .day, value: 1, to: today)!
        let afterTomorrow = cal.date(byAdding: .day, value: 2, to: today)!
        let week = cal.date(byAdding: .day, value: 7, to: today)!
        func sorted(_ a: [TaskItem]) -> [TaskItem] {
            a.sorted { ($0.due ?? .distantFuture, -$0.priority) < ($1.due ?? .distantFuture, -$1.priority) }
        }
        let groups: [(String, (TaskItem) -> Bool)] = [
            ("Просрочено", { ($0.due ?? .distantFuture) < .now }),
            ("Сегодня", { guard let d = $0.due else { return false }; return d >= .now && d < tomorrow }),
            ("Завтра", { guard let d = $0.due else { return false }; return d >= tomorrow && d < afterTomorrow }),
            ("На неделе", { guard let d = $0.due else { return false }; return d >= afterTomorrow && d < week }),
            ("Позже", { guard let d = $0.due else { return false }; return d >= week }),
            ("Без срока", { $0.due == nil }),
        ]
        return groups.compactMap { title, test in
            let g = items.filter(test)
            return g.isEmpty ? nil : Bucket(title: title, items: sorted(g))
        }
    }

    private func toggle(_ task: TaskItem) {
        withAnimation {
            if task.isDone {
                task.status = .todo
            } else {
                task.status = .done
                if let a = task.assignment, a.status == .pending {
                    gradeFor = a
                }
            }
        }
    }
}

struct TaskRow: View {
    let task: TaskItem
    let onToggle: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Button(action: onToggle) {
                Image(systemName: task.isDone ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(task.isDone ? Theme.good : priorityColor)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 4) {
                Text(task.title.isEmpty ? "Без названия" : task.title)
                    .font(.body.weight(.medium))
                    .strikethrough(task.isDone)
                    .foregroundStyle(task.isDone ? Theme.textSecondary : Theme.text)
                HStack(spacing: 8) {
                    if let s = task.subject {
                        HStack(spacing: 4) {
                            Circle().fill(Color(hex: s.colorHex)).frame(width: 7, height: 7)
                            Text(s.name).lineLimit(1)
                        }
                    } else {
                        Text("Личное")
                    }
                    if let d = task.due {
                        Text(Fmt.relative(d))
                            .foregroundStyle(d < .now && !task.isDone ? Theme.bad : Theme.textSecondary)
                    }
                }
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)

                HStack(spacing: 8) {
                    if task.status == .inProgress || task.status == .awaitingGrade {
                        Text(task.status.title)
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Theme.accent.opacity(Theme.softFill), in: Capsule())
                    }
                    if !task.subtasks.isEmpty {
                        Label("\(task.subtasks.filter(\.done).count)/\(task.subtasks.count)", systemImage: "list.bullet")
                            .font(.caption2)
                            .foregroundStyle(Theme.textSecondary)
                    }
                    if let a = task.assignment {
                        Label(a.status.title, systemImage: "flag.checkered")
                            .font(.caption2)
                            .foregroundStyle(Theme.textSecondary)
                        if a.blocking != .none {
                            Text(a.blocking.title)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(a.blocking == .block ? Theme.bad : Theme.warn)
                        }
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)
    }

    private var priorityColor: Color {
        switch task.priority {
        case 2: Theme.bad
        case 0: Theme.textSecondary
        default: Theme.text
        }
    }
}

struct TaskEditor: View {
    @Bindable var task: TaskItem
    let isNew: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: \Subject.name) private var subjects: [Subject]
    @State private var newSubtask = ""
    @State private var gradeFor: Assignment?

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section {
                        TextField("Что сделать", text: $task.title)
                            .font(.headline)
                        TextField("Заметка", text: $task.notes, axis: .vertical)
                            .lineLimit(1...5)
                    }

                    Section {
                        DeadlineFields(item: task, title: "Срок", subjectName: task.subject?.name,
                                       defaultDate: { Calendar.ru.date(bySettingHour: 23, minute: 59, second: 0, of: .now)! })
                        Picker("Приоритет", selection: $task.priority) {
                            Text("Низкий").tag(0)
                            Text("Обычный").tag(1)
                            Text("Высокий").tag(2)
                        }
                        .pickerStyle(.segmented)
                        Picker("Статус", selection: Binding(get: { task.status }, set: { task.status = $0 })) {
                            ForEach(TaskStatus.allCases) { Text($0.title).tag($0) }
                        }
                    }

                    Section("Учёба") {
                        Picker("Предмет", selection: $task.subject) {
                            Text("Личное").tag(nil as Subject?)
                            ForEach(subjects) { Text($0.name).tag($0 as Subject?) }
                        }
                        if let subject = task.subject {
                            Picker("Работа", selection: $task.assignment) {
                                Text("Не связана").tag(nil as Assignment?)
                                ForEach(assignments(of: subject)) { a in
                                    Text("\(a.title) · \(a.module?.number ?? 0) мод.").tag(a as Assignment?)
                                }
                            }
                            if let a = task.assignment {
                                Button {
                                    gradeFor = a
                                } label: {
                                    LabeledContent("Оценка", value: a.normalizedValue.map { "\(Fmt.num($0)) / 10" } ?? a.status.title)
                                }
                            }
                        }
                    }

                    Section("Подзадачи") {
                        ForEach(task.sortedSubtasks) { sub in
                            SubtaskRow(subtask: sub)
                        }
                        .onDelete { idx in
                            let list = task.sortedSubtasks
                            idx.forEach { context.delete(list[$0]) }
                        }
                        HStack {
                            Image(systemName: "plus.circle").foregroundStyle(Theme.textSecondary)
                            TextField("Добавить подзадачу", text: $newSubtask)
                                .onSubmit(addSubtask)
                        }
                    }

                    if !isNew {
                        Section {
                            Button("Удалить задачу", role: .destructive) {
                                context.delete(task)
                                dismiss()
                            }
                        }
                    }
                }
                .listRowBackground(Theme.card)
            }
            .screenBackground()
            .navigationTitle(isNew ? "Новая задача" : "Задача")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if isNew {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Отмена") {
                            context.delete(task)
                            dismiss()
                        }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") {
                        addSubtask()
                        if isNew && task.title.trimmingCharacters(in: .whitespaces).isEmpty {
                            context.delete(task)
                        }
                        dismiss()
                    }
                }
            }
            .onChange(of: task.status) { _, s in
                if s == .done, let a = task.assignment, a.status == .pending { gradeFor = a }
                if s == .awaitingGrade, let a = task.assignment, a.status == .pending { a.status = .awaiting }
            }
            .onChange(of: task.subject) { _, s in
                if task.assignment?.subject != s { task.assignment = nil }
            }
            .sheet(item: $gradeFor) { AssignmentSheet(assignment: $0) }
        }
    }

    private func assignments(of subject: Subject) -> [Assignment] {
        subject.sortedModules.flatMap { m in m.sortedComponents.flatMap(\.sortedAssignments) }
    }

    private func addSubtask() {
        let title = newSubtask.trimmingCharacters(in: .whitespaces)
        guard !title.isEmpty else { return }
        let s = Subtask(title: title, order: (task.subtasks.map(\.order).max() ?? -1) + 1)
        context.insert(s)
        s.task = task
        newSubtask = ""
    }
}

private struct SubtaskRow: View {
    @Bindable var subtask: Subtask

    var body: some View {
        HStack {
            Button {
                subtask.done.toggle()
            } label: {
                Image(systemName: subtask.done ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(subtask.done ? Theme.good : Theme.textSecondary)
            }
            .buttonStyle(.plain)
            TextField("Подзадача", text: $subtask.title)
                .strikethrough(subtask.done)
        }
    }
}

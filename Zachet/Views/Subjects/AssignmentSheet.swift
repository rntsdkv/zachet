import SwiftUI
import SwiftData

struct AssignmentSheet: View {
    @Bindable var assignment: Assignment
    var isNew = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var scoreText: String
    @State private var coefText: String
    @State private var maxText: String
    @State private var newTask: TaskItem?
    @FocusState private var scoreFocused: Bool
    @FocusState private var titleFocused: Bool
    @State private var confirmDeleteElement = false

    init(assignment: Assignment, isNew: Bool = false) {
        self._assignment = Bindable(assignment)
        self.isNew = isNew
        _scoreText = State(initialValue: assignment.score.map(Fmt.num) ?? "")
        _coefText = State(initialValue: Fmt.num(assignment.coefficient))
        _maxText = State(initialValue: Fmt.num(assignment.maxScore))
    }

    private var isGroupWork: Bool { assignment.component?.isGroup ?? false }

    /// For a single-work element the work title and the element name are the same thing.
    private var titleBinding: Binding<String> {
        Binding(
            get: { assignment.title },
            set: { value in
                assignment.title = value
                if let comp = assignment.component, !comp.isGroup { comp.name = value }
            })
    }

    private var deadlinePassed: Bool {
        guard let d = assignment.deadline else { return false }
        return d < .now
    }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section {
                        TextField(isGroupWork ? "Название работы" : "Название элемента", text: titleBinding)
                            .font(.headline)
                            .focused($titleFocused)
                        if let comp = assignment.component, comp.isGroup {
                            LabeledContent("В группе", value: comp.name)
                        }
                        DeadlineFields(item: assignment, title: "Дедлайн", subjectName: assignment.subject?.name,
                                       defaultDate: defaultDeadline)
                        HStack {
                            Text("Макс. балл")
                            Spacer()
                            TextField("10", text: $maxText)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 80)
                                .onChange(of: maxText) { _, v in
                                    if let d = Fmt.parse(v), d > 0 { assignment.maxScore = d }
                                }
                        }
                    }

                    Section {
                        statusButtons
                        if assignment.status == .passed || assignment.status == .late {
                            HStack {
                                Text("Балл")
                                Spacer()
                                TextField("0", text: $scoreText)
                                    .keyboardType(.decimalPad)
                                    .multilineTextAlignment(.trailing)
                                    .frame(width: 80)
                                    .focused($scoreFocused)
                                    .onChange(of: scoreText) { _, v in assignment.score = Fmt.parse(v) }
                                Text("из \(Fmt.num(assignment.maxScore))").foregroundStyle(Theme.textSecondary)
                            }
                        }
                        if assignment.status == .late {
                            HStack {
                                Text("Коэффициент")
                                Spacer()
                                TextField("0.8", text: $coefText)
                                    .keyboardType(.decimalPad)
                                    .multilineTextAlignment(.trailing)
                                    .frame(width: 80)
                                    .onChange(of: coefText) { _, v in
                                        if let d = Fmt.parse(v) { assignment.coefficient = d }
                                    }
                            }
                        }
                        if let v = assignment.normalizedValue {
                            LabeledContent("В расчёт идёт") {
                                Text("\(Fmt.num(v)) / 10").font(.body.weight(.semibold).monospacedDigit())
                            }
                        }
                    } header: {
                        Text("Сдача")
                    } footer: {
                        if assignment.status == .late {
                            Text("Оценка умножается на коэффициент: \(Fmt.num(assignment.score ?? 0)) × \(Fmt.num(assignment.coefficient)).")
                        }
                    }

                    if let comp = assignment.component {
                        Section {
                            ComponentFormulaFields(component: comp, editableName: comp.isGroup)
                        } header: {
                            Text("В формуле")
                        } footer: {
                            Text(ComponentFormulaFields.footer(for: comp))
                        }
                    }

                    Section {
                        Picker("Статус", selection: Binding(get: { assignment.blocking }, set: { assignment.blocking = $0 })) {
                            ForEach(Blocking.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        if assignment.blocking != .none {
                            Stepper("Порог: \(Fmt.num(assignment.threshold))", value: $assignment.threshold, in: 0...10, step: 0.5)
                        }
                        if assignment.blocking == .semi {
                            Stepper("Потолок итога: \(Fmt.num(assignment.ceiling))", value: $assignment.ceiling, in: 0...10, step: 0.5)
                        }
                    } header: {
                        Text("Блокировка")
                    } footer: {
                        switch assignment.blocking {
                        case .none: Text("Влияет на итог только своим весом.")
                        case .semi: Text("Если меньше порога — итог модуля не выше потолка.")
                        case .block: Text("Если меньше порога или не сдано — предмет не закрыт.")
                        }
                    }

                    Section("Задачи") {
                        ForEach(assignment.tasks) { t in
                            Label(t.title.isEmpty ? "Без названия" : t.title,
                                  systemImage: t.isDone ? "checkmark.circle.fill" : "circle")
                        }
                        Button {
                            let t = TaskItem(title: assignment.title, due: assignment.deadline, subject: assignment.subject)
                            t.linkedClassUID = assignment.linkedClassUID
                            t.classLinkRaw = assignment.classLinkRaw
                            context.insert(t)
                            t.assignment = assignment
                            newTask = t
                        } label: {
                            Label("Создать задачу", systemImage: "plus")
                        }
                    }

                    if !isNew {
                        Section {
                            if isGroupWork {
                                Button("Удалить работу", role: .destructive) {
                                    context.delete(assignment)
                                    dismiss()
                                }
                            }
                            Button(isGroupWork ? "Удалить весь элемент «\(assignment.component?.name ?? "")»" : "Удалить элемент",
                                   role: .destructive) {
                                confirmDeleteElement = true
                            }
                        }
                    }
                }
                .listRowBackground(Theme.card)
            }
            .screenBackground()
            .navigationTitle(isNew ? (isGroupWork ? "Новая работа" : "Новый элемент") : (assignment.title.isEmpty ? "Работа" : assignment.title))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if isNew {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Отмена") {
                            if isGroupWork {
                                context.delete(assignment)
                            } else if let comp = assignment.component {
                                context.delete(comp)
                            }
                            dismiss()
                        }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") {
                        if assignment.title.trimmingCharacters(in: .whitespaces).isEmpty {
                            titleBinding.wrappedValue = isGroupWork ? "Работа" : "Элемент"
                        }
                        dismiss()
                    }
                }
            }
            .onAppear { if isNew { titleFocused = true } }
            .confirmationDialog("Удалить элемент со всеми оценками?", isPresented: $confirmDeleteElement, titleVisibility: .visible) {
                Button("Удалить", role: .destructive) {
                    if let comp = assignment.component { context.delete(comp) } else { context.delete(assignment) }
                    dismiss()
                }
            }
            .sheet(item: $newTask) { TaskEditor(task: $0, isNew: true) }
        }
    }

    private var statusButtons: some View {
        let options: [SubmitStatus] = deadlinePassed ? [.passed, .failed, .late, .awaiting] : [.passed, .failed, .awaiting]
        return VStack(spacing: 8) {
            HStack(spacing: 8) {
                ForEach(options.prefix(2)) { statusButton($0) }
            }
            HStack(spacing: 8) {
                ForEach(options.dropFirst(2)) { statusButton($0) }
            }
            if assignment.status != .pending {
                Button("Сбросить статус") { setStatus(.pending) }
                    .font(.caption)
                    .frame(maxWidth: .infinity)
            }
        }
        .buttonStyle(.plain)
        .padding(.vertical, 4)
    }

    private func statusButton(_ s: SubmitStatus) -> some View {
        let selected = assignment.status == s
        let color: Color = switch s {
        case .passed: Theme.good
        case .failed: Theme.bad
        case .late: Theme.warn
        default: Theme.accent
        }
        return Button {
            setStatus(s)
        } label: {
            Label(s == .late ? "После дедлайна" : s.title, systemImage: s.icon)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(color.opacity(selected ? 0.3 : 0.1), in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(color, lineWidth: selected ? 1.5 : 0))
                .foregroundStyle(color)
        }
    }

    private func setStatus(_ s: SubmitStatus) {
        assignment.status = s
        if s == .failed || s == .pending || s == .awaiting {
            assignment.score = nil
            scoreText = ""
        }
        if s != .late {
            assignment.coefficient = 1
            coefText = "1"
        } else if assignment.coefficient == 1 {
            assignment.coefficient = 0.8
            coefText = "0.8"
        }
        if s == .passed || s == .late {
            scoreFocused = true
        }
        for t in assignment.tasks where s != .pending {
            t.status = s == .awaiting ? .awaitingGrade : .done
        }
    }

    private func defaultDeadline() -> Date {
        let tomorrow = Calendar.ru.date(byAdding: .day, value: 7, to: .now)!
        return Calendar.ru.date(bySettingHour: 23, minute: 59, second: 0, of: tomorrow)!
    }
}

import SwiftUI
import SwiftData

struct AgendaDetailSheet: View {
    let item: AgendaItem
    @Environment(\.modelContext) private var context

    var body: some View {
        switch item.source {
        case .classEvent(let event):
            ClassEventDetail(event: event)
        case .custom(let id):
            if let e = context.model(for: id) as? CustomEvent {
                CustomEventEditor(event: e, isNew: false)
            }
        case .assignment(let id):
            if let a = context.model(for: id) as? Assignment {
                AssignmentSheet(assignment: a)
            }
        case .task(let id):
            if let t = context.model(for: id) as? TaskItem {
                TaskEditor(task: t, isNew: false)
            }
        }
    }
}

struct ClassEventDetail: View {
    let event: ClassEvent
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var overrides: [EventOverride]
    @Query(sort: \Subject.name) private var subjects: [Subject]
    @Query private var linkedWorks: [Assignment]
    @Query private var linkedTasks: [TaskItem]
    @Environment(ScheduleStore.self) private var schedule
    @State private var openedWork: Assignment?
    @State private var openedTask: TaskItem?

    init(event: ClassEvent) {
        self.event = event
        let uid = event.uid
        let linkUID: String? = event.uid
        _overrides = Query(filter: #Predicate<EventOverride> { $0.uid == uid })
        _linkedWorks = Query(filter: #Predicate<Assignment> { $0.linkedClassUID == linkUID })
        _linkedTasks = Query(filter: #Predicate<TaskItem> { $0.linkedClassUID == linkUID })
    }

    private var override: EventOverride? { overrides.first }

    /// Tasks linked to this class, except copies of a work that is already listed.
    private var classTasks: [TaskItem] { linkedTasks.filter { !$0.duplicatesWork } }

    private func edit(_ change: (EventOverride) -> Void) {
        if let o = override {
            change(o)
        } else {
            let o = EventOverride(uid: event.uid)
            context.insert(o)
            change(o)
        }
    }

    var body: some View {
        let subject = subjects.first { SubjectName.key($0.name) == SubjectName.key(event.subject) }
        NavigationStack {
            Form {
                Group {
                    TagChips(selection: Binding(
                        get: { override?.tags.first },
                        set: { tag in edit { $0.tags = tag.map { [$0] } ?? [] } }))
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                        .clipShape(.rect)
                    
                    Section {
                        HStack(spacing: 8) {
                            StateButton(title: "Не пойду", icon: "figure.walk.circle", color: Theme.warn,
                                        isOn: override?.skipped ?? false) {
                                edit { o in
                                    o.skipped.toggle()
                                    if o.skipped { o.cancelled = false }
                                }
                            }
                            StateButton(title: "Пара отменена", icon: "xmark.circle", color: Theme.bad,
                                        isOn: override?.cancelled ?? false) {
                                edit { o in
                                    o.cancelled.toggle()
                                    if o.cancelled { o.skipped = false }
                                }
                            }
                        }
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                    }

                    Section {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 8) {
                                Circle().fill(Color(hex: subject?.colorHex ?? Theme.colorHex(for: event.subject))).frame(width: 10, height: 10)
                                Text(event.kind == .other && !event.typeLabel.isEmpty ? event.typeLabel : event.kind.title)
                                    .font(.subheadline).foregroundStyle(Theme.textSecondary)
                            }
                            Text(event.subject).font(.title3.weight(.semibold))
                        }
                        let start = override?.newStart ?? event.start
                        let end = override?.newEnd ?? event.end
                        let pair = PairSlot.matching(start: start, end: end).map { " · \($0.number) пара" } ?? ""
                        LabeledContent("Когда", value: "\(Fmt.date(start, "EE, d MMM")), \(Fmt.time(start))–\(Fmt.time(end))\(pair)")
                        if override?.newStart != nil {
                            LabeledContent("По расписанию", value: "\(Fmt.date(event.start, "EE, d MMM")), \(Fmt.time(event.start))")
                                .foregroundStyle(Theme.textSecondary)
                        }
                        if !event.location.isEmpty { LabeledContent("Где", value: event.location) }
                        if !event.teacher.isEmpty { LabeledContent("Преподаватель", value: event.teacher) }
                    }

                    if !linkedWorks.isEmpty || !classTasks.isEmpty {
                        Section("Сделать к паре") {
                            ForEach(linkedWorks) { a in
                                Button { openedWork = a } label: {
                                    linkedRow(a.title, icon: "flag.checkered", due: a.deadline, link: a.classLink, done: !a.status.isOpen)
                                }
                            }
                            ForEach(classTasks) { t in
                                Button { openedTask = t } label: {
                                    linkedRow(t.title, icon: "checklist", due: t.due, link: t.classLink, done: t.isDone)
                                }
                            }
                        }
                    }

                    Section {
                        Toggle("Пара перенесена", isOn: Binding(
                            get: { override?.newStart != nil },
                            set: { v in
                                edit { o in
                                    o.newStart = v ? event.start : nil
                                    o.newEnd = v ? event.end : nil
                                }
                            }))
                        if let o = override, o.newStart != nil {
                            PairSlotPicker(
                                start: Binding(get: { o.newStart ?? event.start }, set: { o.newStart = $0 }),
                                end: Binding(get: { o.newEnd ?? event.end }, set: { o.newEnd = $0 }))
                        }
                    } header: {
                        Text("Перенос")
                    } footer: {
                        Text("Правки хранятся поверх расписания и не пропадут при обновлении.")
                    }

                    if let subject, let module = GradeInsights.activeAttestation(of: subject) {
                        Section("Оценка по предмету") {
                            let r = GradeInsights.report(module)
                            LabeledContent("Сейчас", value: Fmt.num(r.guaranteed))
                            NeedText(need: r.need(target: subject.target), target: subject.target)
                                .font(.subheadline)
                        }
                    }
                }
                .listRowBackground(Theme.card)
            }
            .screenBackground()
            .environment(\.locale, Fmt.locale)
            .navigationTitle("Пара")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } }
            }
            .listSectionSpacing(12)
            .sheet(item: $openedWork) { AssignmentSheet(assignment: $0) }
            .sheet(item: $openedTask) { TaskEditor(task: $0, isNew: false) }
        }
        // A rescheduled class moves the deadlines linked to it, and their reminders.
        .onDisappear { Notifier.reschedule(context: context, events: schedule.events) }
    }

    private func linkedRow(_ title: String, icon: String, due: Date?, link: ClassLink, done: Bool) -> some View {
        HStack {
            Image(systemName: done ? "checkmark.circle.fill" : icon)
                .foregroundStyle(done ? Theme.good : Theme.warn)
            VStack(alignment: .leading, spacing: 2) {
                Text(title.isEmpty ? "Без названия" : title)
                    .foregroundStyle(done ? Theme.textSecondary : Theme.text)
                    .strikethrough(done)
                Text(link == .atStart ? "сдать на паре" : "накануне" + (due.map { ", до \(Fmt.date($0, "d MMM HH:mm"))" } ?? ""))
                    .font(.caption).foregroundStyle(Theme.textSecondary)
            }
        }
    }
}

struct CustomEventEditor: View {
    @Bindable var event: CustomEvent
    let isNew: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(ScheduleStore.self) private var schedule

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section {
                        TextField("Название", text: $event.title)
                        Picker("Тип", selection: Binding(get: { event.kind }, set: { event.kind = $0 })) {
                            ForEach(ClassKind.allCases) { Label($0.title, systemImage: $0.icon).tag($0) }
                        }
                        Picker("Предмет", selection: $event.subjectName) {
                            Text("Без предмета").tag("")
                            ForEach(schedule.subjectNames, id: \.self) { Text($0).tag($0) }
                        }
                        TextField("Место", text: $event.location)
                    }
                    Section {
                        PairSlotPicker(start: $event.start, end: $event.end)
                    }
                    Section("Что будет") {
                        TagChips(selection: Binding(
                            get: { event.tags.first },
                            set: { event.tags = $0.map { [$0] } ?? [] }))
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Color.clear)
                    }
                    if !isNew {
                        Section {
                            Button("Удалить событие", role: .destructive) {
                                context.delete(event)
                                dismiss()
                            }
                        }
                    }
                }
                .listRowBackground(Theme.card)
            }
            .screenBackground()
            .environment(\.locale, Fmt.locale)
            .navigationTitle(isNew ? "Новое событие" : "Событие")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if isNew {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Отмена") {
                            context.delete(event)
                            dismiss()
                        }
                    }
                }
                ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } }
            }
        }
    }
}

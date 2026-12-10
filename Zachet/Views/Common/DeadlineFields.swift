import SwiftUI
import SwiftData

/// Deadline rows for a work or a task: a plain date, or «к паре» — follows a class from the schedule.
struct DeadlineFields<Item: ClassLinkable & Observable>: View {
    let item: Item
    let title: String
    /// Subject whose classes are offered; `nil` — all classes (personal task).
    let subjectName: String?
    let defaultDate: () -> Date

    @Environment(ScheduleStore.self) private var schedule
    @Query private var overrides: [EventOverride]
    @State private var noClasses = false

    var body: some View {
        Toggle(title, isOn: Binding(
            get: { item.dueDate != nil },
            set: { on in
                item.dueDate = on ? defaultDate() : nil
                if !on { item.linkedClassUID = nil }
            }))

        if item.dueDate != nil {
            Picker("Срок", selection: Binding(get: { item.linkedClassUID != nil }, set: setLinked)) {
                Text("Дата").tag(false)
                Text("К паре").tag(true)
            }
            .pickerStyle(.segmented)

            if let uid = item.linkedClassUID {
                let options = DeadlineLink.candidates(subject: subjectName, current: uid,
                                                      events: schedule.events, overrides: overrides)
                let linked = options.first { $0.id == uid }

                Picker("Пара", selection: Binding(get: { uid }, set: { link(to: $0) })) {
                    ForEach(options) { c in
                        Text(subjectName == nil ? "\(c.event.subject) · \(c.title)" : c.title).tag(c.id)
                    }
                }
                .pickerStyle(.navigationLink)

                Picker("Сделать", selection: Binding(
                    get: { item.classLink },
                    set: { item.classLink = $0; apply() })) {
                    ForEach(ClassLink.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)

                if let due = item.dueDate {
                    LabeledContent("Дедлайн", value: Fmt.date(due, "EE, d MMM, HH:mm"))
                }
                if linked == nil {
                    Text("Пары больше нет в расписании — срок остался прежним.")
                        .font(.caption).foregroundStyle(Theme.warn)
                } else if linked?.cancelled == true {
                    Text("Пара отменена — проверь, когда теперь сдавать.")
                        .font(.caption).foregroundStyle(Theme.warn)
                }
            } else {
                DatePicker("Когда", selection: Binding(get: { item.dueDate ?? .now }, set: { item.dueDate = $0 }))
                    .environment(\.locale, Fmt.locale)
                if noClasses {
                    Text(subjectName == nil ? "В расписании нет ближайших пар." : "У предмета нет ближайших пар в расписании.")
                        .font(.caption).foregroundStyle(Theme.warn)
                }
            }
        }
    }

    private func setLinked(_ linked: Bool) {
        guard linked else {
            item.linkedClassUID = nil
            return
        }
        let options = DeadlineLink.candidates(subject: subjectName, current: nil,
                                              events: schedule.events, overrides: overrides)
        // Start from the nearest class that hasn't begun; the picker below changes it.
        guard let next = options.first(where: { $0.start >= .now }) else {
            noClasses = true
            return
        }
        noClasses = false
        link(to: next.id)
    }

    private func link(to uid: String) {
        item.linkedClassUID = uid
        apply()
    }

    private func apply() {
        guard let uid = item.linkedClassUID,
              let linked = DeadlineLink.resolve(uid: uid, events: schedule.events, overrides: overrides) else { return }
        item.dueDate = item.classLink.deadline(forClassAt: linked.start)
    }
}

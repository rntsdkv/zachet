import SwiftUI
import SwiftData

/// Open work or task linked to a class: something to do before (or hand in at) it.
struct ClassTodo: Hashable {
    let title: String
    let due: Date?
    let link: ClassLink

    var hint: String {
        switch link {
        case .atStart: "сдать на паре"
        case .dayBefore: due.map { "до \(Fmt.date($0, "EE HH:mm"))" } ?? "накануне"
        }
    }

    var isOverdue: Bool { link == .dayBefore && (due ?? .distantFuture) < .now }
}

struct AgendaItem: Identifiable, Hashable {
    enum Source: Hashable {
        case classEvent(ClassEvent)
        case custom(PersistentIdentifier)
        case assignment(PersistentIdentifier)
        case task(PersistentIdentifier)
    }

    let id: String
    let title: String
    let subtitle: String
    let start: Date
    let end: Date?
    let colorHex: String
    let icon: String
    let kind: ClassKind?
    let tags: [EventTag]
    let cancelled: Bool
    let skipped: Bool
    let moved: Bool
    let done: Bool
    let source: Source
    /// For classes: open works and tasks linked to it.
    var todos: [ClassTodo] = []

    var isDeadline: Bool { end == nil }
    var color: Color { Color(hex: colorHex) }
}

struct AgendaFilter {
    var hiddenSubjects: Set<String>
    var hiddenKinds: Set<String>
    var showDeadlines: Bool
    /// Calendar: a deadline «сдать на паре» is shown on its class, not as a separate row at the same time.
    var mergeClassDeadlines = false

    func allows(subject: String) -> Bool { !hiddenSubjects.contains(SubjectName.key(subject)) }
}

struct AgendaData {
    let events: [ClassEvent]
    let overrides: [EventOverride]
    let customs: [CustomEvent]
    let assignments: [Assignment]
    let tasks: [TaskItem]
    let subjects: [Subject]
    let filter: AgendaFilter

    func items(from start: Date, to end: Date) -> [AgendaItem] {
        let byUID = Dictionary(overrides.map { ($0.uid, $0) }, uniquingKeysWith: { a, _ in a })
        let colors = Dictionary(subjects.map { (SubjectName.key($0.name), $0.colorHex) }, uniquingKeysWith: { a, _ in a })
        func color(_ name: String) -> String { colors[SubjectName.key(name)] ?? Theme.colorHex(for: name) }

        var result: [AgendaItem] = []

        var todos: [String: [ClassTodo]] = [:]
        for a in assignments where a.status == .pending {
            guard let uid = a.linkedClassUID else { continue }
            todos[uid, default: []].append(ClassTodo(title: a.title, due: a.deadline, link: ClassLink(rawValue: a.classLinkRaw) ?? .atStart))
        }
        for t in tasks where !t.duplicatesWork && (t.status == .todo || t.status == .inProgress) {
            guard let uid = t.linkedClassUID else { continue }
            todos[uid, default: []].append(ClassTodo(title: t.title.isEmpty ? "Без названия" : t.title, due: t.due, link: ClassLink(rawValue: t.classLinkRaw) ?? .atStart))
        }

        let classUIDs = Set(events.map(\.uid))
        func shownOnClass(_ uid: String?, _ linkRaw: String) -> Bool {
            guard filter.mergeClassDeadlines, let uid, classUIDs.contains(uid) else { return false }
            return ClassLink(rawValue: linkRaw) ?? .atStart == .atStart
        }

        for e in events {
            let o = byUID[e.uid]
            let s = o?.newStart ?? e.start
            let en = o?.newEnd ?? e.end
            guard s < end, en > start else { continue }
            guard filter.allows(subject: e.subject), !filter.hiddenKinds.contains(e.kind.rawValue) else { continue }
            let sub = [e.kind == .other ? e.typeLabel : e.kind.title, e.location.components(separatedBy: ",").first ?? ""]
                .filter { !$0.isEmpty }.joined(separator: " · ")
            result.append(AgendaItem(
                id: e.id, title: e.subject, subtitle: sub, start: s, end: en,
                colorHex: color(e.subject), icon: e.kind.icon, kind: e.kind,
                tags: o?.tags ?? [], cancelled: o?.cancelled ?? false,
                skipped: o?.skipped ?? false, moved: o?.newStart != nil, done: false,
                source: .classEvent(e), todos: todos[e.uid] ?? []))
        }

        for c in customs where c.start < end && c.end > start {
            guard filter.allows(subject: c.subjectName), !filter.hiddenKinds.contains(c.kind.rawValue) else { continue }
            result.append(AgendaItem(
                id: "custom_\(c.persistentModelID.hashValue)", title: c.title,
                subtitle: [c.kind.title, c.subjectName].filter { !$0.isEmpty }.joined(separator: " · "),
                start: c.start, end: c.end, colorHex: c.subjectName.isEmpty ? "#ADB5BD" : color(c.subjectName),
                icon: c.kind.icon, kind: c.kind, tags: c.tags, cancelled: false, skipped: false, moved: false, done: false,
                source: .custom(c.persistentModelID)))
        }

        guard filter.showDeadlines else { return result.sorted { $0.start < $1.start } }

        for a in assignments {
            guard let d = a.deadline, d >= start, d < end, !shownOnClass(a.linkedClassUID, a.classLinkRaw) else { continue }
            let subjectName = a.subject?.name ?? ""
            guard filter.allows(subject: subjectName) else { continue }
            result.append(AgendaItem(
                id: "asg_\(a.persistentModelID.hashValue)", title: a.title,
                subtitle: [subjectName, a.blocking == .none ? "" : a.blocking.title].filter { !$0.isEmpty }.joined(separator: " · "),
                start: d, end: nil, colorHex: a.subject?.colorHex ?? "#ADB5BD", icon: "flag.checkered",
                kind: nil, tags: [], cancelled: false, skipped: false, moved: false, done: !a.status.isOpen,
                source: .assignment(a.persistentModelID)))
        }

        for t in tasks {
            guard let d = t.due, d >= start, d < end, !t.duplicatesWork,
                  !shownOnClass(t.linkedClassUID, t.classLinkRaw) else { continue }
            if let s = t.subject, !filter.allows(subject: s.name) { continue }
            result.append(AgendaItem(
                id: "task_\(t.persistentModelID.hashValue)", title: t.title.isEmpty ? "Без названия" : t.title,
                subtitle: t.subject?.name ?? "Личное", start: d, end: nil,
                colorHex: t.subject?.colorHex ?? "#ADB5BD", icon: "checklist",
                kind: nil, tags: [], cancelled: false, skipped: false, moved: false, done: t.isDone,
                source: .task(t.persistentModelID)))
        }

        return result.sorted { $0.start < $1.start }
    }

    func items(on day: Date) -> [AgendaItem] {
        let s = Calendar.ru.startOfDay(for: day)
        return items(from: s, to: Calendar.ru.date(byAdding: .day, value: 1, to: s)!)
    }
}

/// Reads filter settings and all calendar sources for a view.
struct AgendaQuery: DynamicProperty {
    @Environment(ScheduleStore.self) private var schedule
    @Query private var overrides: [EventOverride]
    @Query private var customs: [CustomEvent]
    @Query private var assignments: [Assignment]
    @Query private var tasks: [TaskItem]
    @Query private var subjects: [Subject]
    @AppStorage("hiddenSubjects") private var hiddenSubjectsRaw = ""
    @AppStorage("hiddenKinds") private var hiddenKindsRaw = ""
    @AppStorage("showDeadlines") private var showDeadlines = true

    @MainActor var data: AgendaData {
        AgendaData(
            events: schedule.events, overrides: overrides, customs: customs,
            assignments: assignments, tasks: tasks, subjects: subjects,
            filter: AgendaFilter(
                hiddenSubjects: Set(hiddenSubjectsRaw.split(separator: "\n").map(String.init)),
                hiddenKinds: Set(hiddenKindsRaw.split(separator: "\n").map(String.init)),
                showDeadlines: showDeadlines,
                mergeClassDeadlines: true))
    }

    @MainActor var unfiltered: AgendaData {
        AgendaData(
            events: schedule.events, overrides: overrides, customs: customs,
            assignments: assignments, tasks: tasks, subjects: subjects,
            filter: AgendaFilter(hiddenSubjects: [], hiddenKinds: [], showDeadlines: true))
    }
}

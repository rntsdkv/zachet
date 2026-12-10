import Foundation
import SwiftData

/// Something with a deadline that can follow a class from the schedule: a work or a task.
@MainActor
protocol ClassLinkable: AnyObject {
    var dueDate: Date? { get set }
    var linkedClassUID: String? { get set }
    var classLinkRaw: String { get set }
}

extension ClassLinkable {
    var classLink: ClassLink {
        get { ClassLink(rawValue: classLinkRaw) ?? .atStart }
        set { classLinkRaw = newValue.rawValue }
    }
}

extension Assignment: ClassLinkable {
    var dueDate: Date? {
        get { deadline }
        set { deadline = newValue }
    }
}

extension TaskItem: ClassLinkable {
    var dueDate: Date? {
        get { due }
        set { due = newValue }
    }
}

/// A class as it will actually happen: the schedule with my edits applied.
struct LinkedClass: Identifiable, Hashable {
    let event: ClassEvent
    let start: Date
    let end: Date
    let cancelled: Bool

    var id: String { event.uid }

    var title: String {
        let pair = PairSlot.matching(start: start, end: end).map { " · \($0.number) пара" } ?? ""
        return "\(Fmt.date(start, "EE, d MMM")), \(Fmt.time(start))\(pair) · \(event.kind == .other ? event.typeLabel : event.kind.title)"
    }
}

@MainActor
enum DeadlineLink {
    static func resolve(uid: String, events: [ClassEvent], overrides: [EventOverride]) -> LinkedClass? {
        guard let e = events.first(where: { $0.uid == uid }) else { return nil }
        let o = overrides.first { $0.uid == uid }
        return LinkedClass(event: e, start: o?.newStart ?? e.start, end: o?.newEnd ?? e.end, cancelled: o?.cancelled ?? false)
    }

    /// Classes to pick from: this subject's (or all, for a personal task) from today on, plus the current link.
    static func candidates(subject: String?, current: String?, events: [ClassEvent],
                           overrides: [EventOverride]) -> [LinkedClass] {
        let byUID = Dictionary(overrides.map { ($0.uid, $0) }, uniquingKeysWith: { a, _ in a })
        let today = Calendar.ru.startOfDay(for: .now)
        let key = subject.map(SubjectName.key)
        return events.compactMap { e -> LinkedClass? in
            let o = byUID[e.uid]
            let c = LinkedClass(event: e, start: o?.newStart ?? e.start, end: o?.newEnd ?? e.end, cancelled: o?.cancelled ?? false)
            if e.uid == current { return c }
            guard c.start >= today, !c.cancelled else { return nil }
            if let key, SubjectName.key(e.subject) != key { return nil }
            return c
        }
        .sorted { $0.start < $1.start }
    }

    /// Moves linked deadlines after the schedule refreshed or a class was rescheduled.
    /// A link to a class that disappeared from the schedule keeps its last date.
    static func sync(context: ModelContext, events: [ClassEvent]) {
        let overrides = (try? context.fetch(FetchDescriptor<EventOverride>())) ?? []
        let items: [any ClassLinkable] =
            ((try? context.fetch(FetchDescriptor<Assignment>())) ?? []).filter { $0.linkedClassUID != nil }
            + ((try? context.fetch(FetchDescriptor<TaskItem>())) ?? []).filter { $0.linkedClassUID != nil }
        for item in items {
            guard let uid = item.linkedClassUID,
                  let linked = resolve(uid: uid, events: events, overrides: overrides) else { continue }
            let date = item.classLink.deadline(forClassAt: linked.start)
            if item.dueDate != date { item.dueDate = date }
        }
    }
}

#if DEBUG
extension DeadlineLink {
    /// Debug hook: `-deadlineLinkTest YES` links the first graded-subject work to its next class,
    /// moves that class by a day and prints how the deadline followed. The link stays for UI checks.
    static func selfTest(context: ModelContext, events: [ClassEvent]) {
        let works = (try? context.fetch(FetchDescriptor<Assignment>())) ?? []
        guard let work = works.first(where: { $0.title.hasPrefix("RAT") }) ?? works.first,
              let subject = work.subject?.name,
              let next = candidates(subject: subject, current: nil, events: events, overrides: []).first(where: { $0.start > .now })
        else { return print("DEADLINE LINK TEST: no work or class") }

        work.linkedClassUID = next.id
        work.classLink = .dayBefore
        sync(context: context, events: events)
        let eve = work.deadline!
        work.classLink = .atStart
        sync(context: context, events: events)
        let atClass = work.deadline!

        let o = EventOverride(uid: next.id)
        o.newStart = next.start.addingTimeInterval(86400)
        o.newEnd = next.end.addingTimeInterval(86400)
        context.insert(o)
        sync(context: context, events: events)
        let moved = work.deadline!
        context.delete(o)
        try? context.save()
        work.classLink = .dayBefore
        sync(context: context, events: events)
        try? context.save()

        // A personal task handed in at the very next class, to see hints on «Сегодня» and in the calendar.
        let tasks = (try? context.fetch(FetchDescriptor<TaskItem>())) ?? []
        if let task = tasks.first(where: { $0.assignment == nil && !$0.isDone }),
           let first = candidates(subject: nil, current: nil, events: events, overrides: []).first(where: { $0.start > .now }) {
            task.linkedClassUID = first.id
            task.classLink = .atStart
            // Also tie it to the work, as in the bug report: it must stay on the class card.
            task.subject = work.subject
            task.assignment = work
            sync(context: context, events: events)
            try? context.save()
            print("DEADLINE LINK TEST: задача «\(task.title)» → \(first.event.subject), \(first.title)")
        }

        let f = { (d: Date) in Fmt.date(d, "EE d MMM HH:mm") }
        print("DEADLINE LINK TEST: \(work.title) → \(next.title)")
        print("DEADLINE LINK TEST: накануне \(f(eve)) · на паре \(f(atClass)) · после переноса на день \(f(moved)) · вернули \(f(work.deadline!))")
    }
}
#endif

import Foundation
import SwiftData
import UserNotifications

@MainActor
enum Notifier {
    static func requestAuthorization() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    static func reschedule(context: ModelContext, events: [ClassEvent]) {
        // Linked deadlines first follow their classes, so reminders use the actual dates.
        DeadlineLink.sync(context: context, events: events)
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        guard UserDefaults.standard.object(forKey: "notificationsOn") as? Bool ?? true else { return }

        struct Pending { let date: Date; let title: String; let body: String }
        var pending: [Pending] = []
        let now = Date.now

        func deadline(_ due: Date, title: String, subject: String?, link: ClassLink?) {
            switch link {
            case .atStart:
                // Handed in at the class: the evening before and an hour before the class, not at 6 a.m.
                let body = [subject, "сдать на паре в \(Fmt.time(due))"].compactMap { $0 }.joined(separator: " · ")
                let eve = Calendar.ru.date(byAdding: .day, value: -1, to: due)!
                if let evening = Calendar.ru.date(bySettingHour: 20, minute: 0, second: 0, of: eve) {
                    pending.append(Pending(date: evening, title: "Завтра на паре: \(title)", body: body))
                }
                pending.append(Pending(date: due.addingTimeInterval(-3600), title: "Через час пара: \(title)", body: body))
            case .dayBefore, nil:
                let suffix = link == .dayBefore ? " · накануне пары" : ""
                let body = [subject, "дедлайн \(Fmt.date(due, "d MMM, HH:mm"))\(suffix)"].compactMap { $0 }.joined(separator: " · ")
                pending.append(Pending(date: due.addingTimeInterval(-24 * 3600), title: "Завтра: \(title)", body: body))
                pending.append(Pending(date: due.addingTimeInterval(-3 * 3600), title: "Через 3 часа: \(title)", body: body))
            }
        }

        let tasks = (try? context.fetch(FetchDescriptor<TaskItem>())) ?? []
        for t in tasks where !t.isDone && !t.duplicatesWork {
            if let due = t.due {
                deadline(due, title: t.title, subject: t.subject?.name, link: t.linkedClassUID == nil ? nil : t.classLink)
            }
        }

        let assignments = (try? context.fetch(FetchDescriptor<Assignment>())) ?? []
        for a in assignments where a.status == .pending {
            if let due = a.deadline {
                deadline(due, title: a.title, subject: a.subject?.name, link: a.linkedClassUID == nil ? nil : a.classLink)
            }
        }

        let overrides = (try? context.fetch(FetchDescriptor<EventOverride>())) ?? []
        let byUID = Dictionary(overrides.map { ($0.uid, $0) }, uniquingKeysWith: { a, _ in a })
        for e in events {
            guard let o = byUID[e.uid], !o.cancelled, !o.skipped, !o.tags.isEmpty else { continue }
            let start = o.newStart ?? e.start
            pending.append(Pending(
                date: start.addingTimeInterval(-3600),
                title: "Через час: \(e.subject)",
                body: o.tags.map(\.title).joined(separator: ", ")))
        }

        let customs = (try? context.fetch(FetchDescriptor<CustomEvent>())) ?? []
        for c in customs where !c.tags.isEmpty {
            pending.append(Pending(date: c.start.addingTimeInterval(-3600), title: "Через час: \(c.title)",
                                   body: c.tags.map(\.title).joined(separator: ", ")))
        }

        for (i, p) in pending.filter({ $0.date > now }).sorted(by: { $0.date < $1.date }).prefix(60).enumerated() {
            let content = UNMutableNotificationContent()
            content.title = p.title
            content.body = p.body
            content.sound = .default
            let comps = Calendar.ru.dateComponents([.year, .month, .day, .hour, .minute], from: p.date)
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            center.add(UNNotificationRequest(identifier: "zachet_\(i)", content: content, trigger: trigger))
        }
    }
}

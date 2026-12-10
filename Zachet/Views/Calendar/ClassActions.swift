import SwiftUI
import SwiftData

extension View {
    /// Swipe and long-press actions for a scheduled class: cancelled / not going / rescheduled.
    /// A full swipe marks the class as cancelled. Other agenda items are left untouched.
    func classActions(_ item: AgendaItem, onReschedule: @escaping (AgendaItem) -> Void) -> some View {
        modifier(ClassActionsModifier(item: item, onReschedule: onReschedule))
    }
}

private struct ClassActionsModifier: ViewModifier {
    let item: AgendaItem
    let onReschedule: (AgendaItem) -> Void
    @Environment(\.modelContext) private var context

    func body(content: Content) -> some View {
        if case .classEvent(let event) = item.source {
            content
                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                    buttons(event)
                }
                .contextMenu {
                    buttons(event)
                }
        } else {
            content
        }
    }

    @ViewBuilder
    private func buttons(_ event: ClassEvent) -> some View {
        if item.cancelled || item.skipped || item.moved {
            Button {
                edit(event) { o in
                    o.cancelled = false
                    o.skipped = false
                    o.newStart = nil
                    o.newEnd = nil
                }
            } label: {
                Label("Как в расписании", systemImage: "arrow.uturn.backward")
            }
            .tint(Theme.neutral)
        }
        if !item.cancelled {
            Button {
                edit(event) { o in
                    o.cancelled = true
                    o.skipped = false
                }
            } label: {
                Label("Отменена", systemImage: "xmark.circle")
            }
            .tint(Theme.bad)
        }
        if !item.skipped && !item.cancelled {
            Button {
                edit(event) { $0.skipped = true }
            } label: {
                Label("Не пойду", systemImage: "figure.walk.departure")
            }
            .tint(Theme.warn)
        }
        if !item.cancelled {
            Button {
                edit(event) { o in
                    if o.newStart == nil {
                        o.newStart = event.start
                        o.newEnd = event.end
                    }
                }
                onReschedule(item)
            } label: {
                Label("Перенесена", systemImage: "calendar.badge.clock")
            }
            .tint(Theme.moved)
        }
    }

    private func edit(_ event: ClassEvent, _ change: (EventOverride) -> Void) {
        let uid = event.uid
        let existing = try? context.fetch(FetchDescriptor<EventOverride>(predicate: #Predicate { $0.uid == uid })).first
        let o = existing ?? {
            let new = EventOverride(uid: uid)
            context.insert(new)
            return new
        }()
        withAnimation { change(o) }
    }
}

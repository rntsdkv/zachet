import SwiftUI

/// Day + pair number picker. «Другое» falls back to exact start/end times.
struct PairSlotPicker: View {
    @Binding var start: Date
    @Binding var end: Date
    @State private var customTime: Bool

    init(start: Binding<Date>, end: Binding<Date>) {
        _start = start
        _end = end
        _customTime = State(initialValue: PairSlot.matching(start: start.wrappedValue, end: end.wrappedValue) == nil)
    }

    private var selected: PairSlot? {
        customTime ? nil : PairSlot.matching(start: start, end: end)
    }

    var body: some View {
        DatePicker("День", selection: Binding(get: { start }, set: moveDay), displayedComponents: .date)

        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Пара")
                Spacer()
                Text(selected.map { "\($0.number) пара · \($0.timeText)" } ?? "своё время")
                    .foregroundStyle(Theme.textSecondary)
                    .monospacedDigit()
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                ForEach(PairSlot.all) { slot in
                    tile(title: "\(slot.number)", subtitle: slot.startText, isOn: selected == slot) {
                        let interval = slot.interval(on: start)
                        start = interval.start
                        end = interval.end
                        customTime = false
                    }
                }
                tile(title: "…", subtitle: "Другое", isOn: selected == nil) {
                    customTime = true
                }
            }
        }
        .padding(.vertical, 4)

        if selected == nil {
            DatePicker("Начало", selection: Binding(
                get: { start },
                set: { new in
                    let duration = end.timeIntervalSince(start)
                    start = new
                    end = new.addingTimeInterval(max(duration, 15 * 60))
                }), displayedComponents: .hourAndMinute)
            DatePicker("Конец", selection: $end, in: start..., displayedComponents: .hourAndMinute)
        }
    }

    private func tile(title: String, subtitle: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Text(title).font(.headline.monospacedDigit())
                Text(subtitle).font(.caption2.monospacedDigit()).foregroundStyle(Theme.textSecondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(isOn ? Theme.accent.opacity(Theme.selectedFill) : Theme.cardRaised, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(isOn ? Theme.accent : .clear, lineWidth: 1.5))
        }
        .buttonStyle(.borderless)
        .foregroundStyle(Theme.text)
    }

    /// Changing the day keeps the chosen times.
    private func moveDay(_ day: Date) {
        let cal = Calendar.ru
        func onDay(_ time: Date) -> Date {
            let c = cal.dateComponents([.hour, .minute], from: time)
            return cal.date(bySettingHour: c.hour ?? 0, minute: c.minute ?? 0, second: 0, of: day)!
        }
        let newStart = onDay(start)
        let newEnd = onDay(end)
        start = newStart
        end = max(newEnd, newStart)
    }
}

import Foundation

/// Fixed class time slots («пары»).
struct PairSlot: Identifiable, Hashable {
    let number: Int
    let startMinutes: Int
    let endMinutes: Int

    var id: Int { number }

    static let all: [PairSlot] = [
        (9 * 60 + 30, 10 * 60 + 50),
        (11 * 60 + 10, 12 * 60 + 30),
        (13 * 60, 14 * 60 + 20),
        (14 * 60 + 40, 16 * 60),
        (16 * 60 + 20, 17 * 60 + 40),
        (18 * 60 + 10, 19 * 60 + 30),
        (19 * 60 + 40, 21 * 60),
    ].enumerated().map { PairSlot(number: $0.offset + 1, startMinutes: $0.element.0, endMinutes: $0.element.1) }

    var startText: String { Self.format(startMinutes) }
    var timeText: String { "\(Self.format(startMinutes))–\(Self.format(endMinutes))" }

    func interval(on day: Date) -> (start: Date, end: Date) {
        let cal = Calendar.ru
        let start = cal.date(bySettingHour: startMinutes / 60, minute: startMinutes % 60, second: 0, of: day)!
        let end = cal.date(bySettingHour: endMinutes / 60, minute: endMinutes % 60, second: 0, of: day)!
        return (start, end)
    }

    static func matching(start: Date, end: Date) -> PairSlot? {
        let cal = Calendar.ru
        guard cal.isDate(start, inSameDayAs: end) else { return nil }
        func minutes(_ d: Date) -> Int { cal.component(.hour, from: d) * 60 + cal.component(.minute, from: d) }
        return all.first { $0.startMinutes == minutes(start) && $0.endMinutes == minutes(end) }
    }

    private static func format(_ m: Int) -> String {
        String(format: "%d:%02d", m / 60, m % 60)
    }
}

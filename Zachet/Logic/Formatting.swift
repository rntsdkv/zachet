import SwiftUI

extension Calendar {
    static let ru: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.locale = Locale(identifier: "ru_RU")
        c.firstWeekday = 2
        return c
    }()
}

enum Fmt {
    static let locale = Locale(identifier: "ru_RU")
    private static var formatters: [String: DateFormatter] = [:]

    static func num(_ d: Double) -> String {
        let r = (d * 100).rounded() / 100
        if r == r.rounded() { return String(Int(r)) }
        return String(format: r * 10 == (r * 10).rounded() ? "%.1f" : "%.2f", r)
    }

    /// Needed scores are rounded up so the promise holds.
    static func need(_ d: Double) -> String {
        num((d * 10 - 1e-6).rounded(.up) / 10)
    }

    static func parse(_ s: String) -> Double? {
        Double(s.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "."))
    }

    static func date(_ d: Date, _ format: String) -> String {
        let f: DateFormatter
        if let cached = formatters[format] {
            f = cached
        } else {
            f = DateFormatter()
            f.locale = locale
            f.dateFormat = format
            formatters[format] = f
        }
        return f.string(from: d)
    }

    static func time(_ d: Date) -> String { date(d, "HH:mm") }

    static func relative(_ d: Date) -> String {
        let cal = Calendar.ru
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: .now), to: cal.startOfDay(for: d)).day ?? 0
        let t = time(d)
        switch days {
        case ..<(-1): return "просрочено на \(-days) дн."
        case -1: return d < .now ? "вчера, \(t)" : "вчера"
        case 0: return d < .now ? "сегодня \(t), просрочено" : "сегодня до \(t)"
        case 1: return "завтра до \(t)"
        case 2...6: return "\(date(d, "EEEE")), \(t)"
        default: return date(d, "d MMM, HH:mm")
        }
    }
}

extension String {
    /// «понедельник, 14 сентября» → «Понедельник, 14 сентября» (unlike `.capitalized`, which touches every word).
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

enum Plural {
    /// Russian plural: 1 пара, 2 пары, 5 пар.
    static func ru(_ n: Int, _ one: String, _ few: String, _ many: String) -> String {
        let m10 = n % 10, m100 = n % 100
        if m10 == 1 && m100 != 11 { return "\(n) \(one)" }
        if (2...4).contains(m10) && !(12...14).contains(m100) { return "\(n) \(few)" }
        return "\(n) \(many)"
    }
}

import Foundation
import Observation

enum ClassKind: String, CaseIterable, Identifiable, Codable {
    case lecture, seminar, practice, nis, control, exam, review, consultation, other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .lecture: "Лекция"
        case .seminar: "Семинар"
        case .practice: "Практика"
        case .nis: "НИС"
        case .control: "Контроль"
        case .exam: "Экзамен"
        case .review: "Показ работ"
        case .consultation: "Консультация"
        case .other: "Другое"
        }
    }

    var icon: String {
        switch self {
        case .lecture: "text.book.closed"
        case .seminar: "bubble.left.and.bubble.right"
        case .practice: "hammer"
        case .nis: "flask"
        case .control: "checkmark.seal"
        case .exam: "graduationcap"
        case .review: "eye"
        case .consultation: "questionmark.bubble"
        case .other: "calendar"
        }
    }

    static func from(type raw: String) -> ClassKind {
        let t = raw.lowercased()
        if t.contains("лекц") { return .lecture }
        if t.contains("научно-исслед") { return .nis }
        if t.contains("семинар") { return .seminar }
        if t.contains("практич") { return .practice }
        if t.contains("экзамен") || t.contains("final assessment") { return .exam }
        if t.contains("контрол") { return .control }
        if t.contains("показ работ") { return .review }
        if t.contains("консультац") { return .consultation }
        return .other
    }
}

struct ClassEvent: Codable, Identifiable, Hashable {
    let uid: String
    let subject: String
    let kind: ClassKind
    let typeLabel: String
    let teacher: String
    let location: String
    let start: Date
    let end: Date

    var id: String { "\(uid)_\(Int(start.timeIntervalSince1970))" }
}

enum SubjectName {
    private static let languageSuffix = try! NSRegularExpression(pattern: #"\s*\((рус|англ|eng|en|ru)\)\s*$"#, options: [.caseInsensitive])

    static func normalize(_ raw: String) -> String {
        let s = raw.trimmingCharacters(in: .whitespaces)
        let range = NSRange(s.startIndex..., in: s)
        return languageSuffix.stringByReplacingMatches(in: s, range: range, withTemplate: "")
    }

    static func key(_ raw: String) -> String {
        normalize(raw).lowercased().replacingOccurrences(of: "ё", with: "е")
    }
}

enum ICSParser {
    static func parse(_ text: String) -> [ClassEvent] {
        let unfolded = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\n ", with: "")
            .replacingOccurrences(of: "\n\t", with: "")

        var events: [ClassEvent] = []
        var current: [String: (params: String, value: String)]?

        for line in unfolded.split(separator: "\n", omittingEmptySubsequences: true) {
            if line == "BEGIN:VEVENT" {
                current = [:]
            } else if line == "END:VEVENT" {
                if let props = current, let event = makeEvent(props) { events.append(event) }
                current = nil
            } else if current != nil, let colon = line.firstIndex(of: ":") {
                let head = line[..<colon]
                let value = String(line[line.index(after: colon)...])
                let parts = head.split(separator: ";", maxSplits: 1)
                let name = String(parts[0])
                let params = parts.count > 1 ? String(parts[1]) : ""
                current?[name] = (params, value)
            }
        }
        return events
    }

    private static func makeEvent(_ p: [String: (params: String, value: String)]) -> ClassEvent? {
        guard let startProp = p["DTSTART"], let start = date(startProp.value, params: startProp.params) else { return nil }
        let end = p["DTEND"].flatMap { date($0.value, params: $0.params) } ?? start.addingTimeInterval(80 * 60)
        let summary = unescape(p["SUMMARY"]?.value ?? "")
        let parts = summary.components(separatedBy: " · ")
        let subject = SubjectName.normalize(parts.first ?? summary)
        let typeLabel = parts.count >= 3 ? parts[1] : ""
        let teacher = parts.count >= 3 ? parts[2...].joined(separator: " · ") : (parts.count == 2 ? parts[1] : "")
        return ClassEvent(
            uid: p["UID"]?.value ?? UUID().uuidString,
            subject: subject,
            kind: ClassKind.from(type: typeLabel),
            typeLabel: typeLabel,
            teacher: teacher,
            location: unescape(p["LOCATION"]?.value ?? ""),
            start: start,
            end: end
        )
    }

    private static func unescape(_ s: String) -> String {
        s.replacingOccurrences(of: "\\n", with: "\n")
            .replacingOccurrences(of: "\\,", with: ",")
            .replacingOccurrences(of: "\\;", with: ";")
            .replacingOccurrences(of: "\\\\", with: "\\")
    }

    private static func date(_ value: String, params: String) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        if params.contains("VALUE=DATE") || value.count == 8 {
            f.dateFormat = "yyyyMMdd"
            f.timeZone = TimeZone(identifier: "Europe/Moscow")
            return f.date(from: value)
        }
        if value.hasSuffix("Z") {
            f.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
            f.timeZone = TimeZone(identifier: "UTC")
            return f.date(from: value)
        }
        f.dateFormat = "yyyyMMdd'T'HHmmss"
        var tz = TimeZone(identifier: "Europe/Moscow")
        if let range = params.range(of: "TZID=") {
            let id = params[range.upperBound...].split(separator: ";").first.map(String.init) ?? ""
            tz = TimeZone(identifier: id) ?? tz
        }
        f.timeZone = tz
        return f.date(from: value)
    }
}

enum AcademicCalendar {
    /// Aug 1 of the academic year containing `date`.
    static func yearStart(for date: Date) -> Date {
        let cal = Calendar.ru
        let y = cal.component(.year, from: date)
        let m = cal.component(.month, from: date)
        return cal.date(from: DateComponents(year: m >= 8 ? y : y - 1, month: 8, day: 1))!
    }

    static func yearLabel(for date: Date = .now) -> String {
        let y = Calendar.ru.component(.year, from: yearStart(for: date))
        return "\(y)/\(y + 1)"
    }

    static func autoModule(for date: Date = .now) -> Int {
        switch Calendar.ru.component(.month, from: date) {
        case 9, 10: 1
        case 11, 12: 2
        case 1, 2, 3: 3
        default: 4
        }
    }

    static var currentModule: Int {
        let override = UserDefaults.standard.integer(forKey: "moduleOverride")
        return (1...4).contains(override) ? override : autoModule()
    }
}

/// Downloads a calendar subscription and checks that it really is a schedule.
enum ScheduleLoader {
    struct Loaded {
        /// Classes from the start of this academic year.
        let events: [ClassEvent]
        /// All events in the file, including past years.
        let totalInFile: Int

        var subjects: [String] { Array(Set(events.map(\.subject))).filter { !$0.isEmpty }.sorted() }
    }

    enum Failure: LocalizedError, Equatable {
        case empty
        case badLink
        case offline
        case hostNotFound
        case timeout
        case network(String)
        case http(Int)
        case notCalendar

        var errorDescription: String? {
            switch self {
            case .empty: "Вставь ссылку на календарь."
            case .badLink: "Это не похоже на ссылку. Она начинается с webcal:// или https://."
            case .offline: "Нет интернета. Проверь подключение и попробуй ещё раз."
            case .hostNotFound: "Сервер из ссылки не найден. Проверь, что ссылка скопирована целиком."
            case .timeout: "Сервер не ответил. Попробуй ещё раз."
            case .network(let text): "Не удалось загрузить календарь: \(text)"
            case .http(400), .http(401), .http(403), .http(404), .http(410):
                "Календарь по ссылке недоступен. Проверь, что в его настройках включён «Публичный календарь», и скопируй ссылку заново."
            case .http(let code): "Сервер календаря ответил ошибкой \(code). Попробуй позже."
            case .notCalendar: "По ссылке не календарь. Скопируй ссылку через «Поделиться ссылкой» в настройках календаря."
            }
        }
    }

    static func url(from raw: String) -> URL? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.lowercased().hasPrefix("webcal://") {
            s = "https://" + s.dropFirst("webcal://".count)
        } else if !s.contains("://") {
            s = "https://" + s
        }
        guard let url = URL(string: s), let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http", let host = url.host, host.contains(".") else { return nil }
        return url
    }

    static func load(_ raw: String) async throws -> Loaded {
        guard !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw Failure.empty }
        guard let url = url(from: raw) else { throw Failure.badLink }

        let data: Data
        let response: URLResponse
        do {
            var request = URLRequest(url: url)
            request.timeoutInterval = 20
            (data, response) = try await URLSession.shared.data(for: request)
        } catch let error as URLError {
            switch error.code {
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed: throw Failure.offline
            case .cannotFindHost, .dnsLookupFailed, .badURL, .unsupportedURL: throw Failure.hostNotFound
            case .timedOut: throw Failure.timeout
            default: throw Failure.network(error.localizedDescription)
            }
        }
        if let http = response as? HTTPURLResponse, http.statusCode != 200 {
            throw Failure.http(http.statusCode)
        }
        return try parse(String(decoding: data, as: UTF8.self))
    }

    /// Validates and parses calendar text. An empty but valid calendar is not an error — the caller warns.
    static func parse(_ text: String) throws -> Loaded {
        guard text.contains("BEGIN:VCALENDAR") else { throw Failure.notCalendar }
        let cutoff = AcademicCalendar.yearStart(for: .now)
        let all = ICSParser.parse(text)
        return Loaded(events: all.filter { $0.start >= cutoff }.sorted { $0.start < $1.start }, totalInFile: all.count)
    }
}

@MainActor
@Observable
final class ScheduleStore {
    var events: [ClassEvent] = []
    var lastUpdated: Date?
    var isLoading = false
    var errorText: String?
    var urlString: String {
        didSet { UserDefaults.standard.set(urlString, forKey: "scheduleURL") }
    }

    private struct Cache: Codable {
        let events: [ClassEvent]
        let updated: Date
    }

    private static var cacheURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("schedule.json")
    }

    init() {
        urlString = UserDefaults.standard.string(forKey: "scheduleURL") ?? ""
        if let data = try? Data(contentsOf: Self.cacheURL), let cache = try? JSONDecoder().decode(Cache.self, from: data) {
            events = cache.events
            lastUpdated = cache.updated
        }
    }

    var hasLink: Bool { !urlString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    func refresh() async {
        guard hasLink, !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let loaded = try await ScheduleLoader.load(urlString)
            store(loaded.events)
            errorText = nil
        } catch {
            errorText = (error as? ScheduleLoader.Failure)?.errorDescription ?? "Не удалось обновить расписание"
        }
    }

    /// Saves a link that was just checked, together with the classes it returned.
    func connect(_ link: String, loaded: ScheduleLoader.Loaded) {
        urlString = link.trimmingCharacters(in: .whitespacesAndNewlines)
        store(loaded.events)
        errorText = nil
    }

    private func store(_ parsed: [ClassEvent]) {
        events = parsed
        lastUpdated = .now
        if let data = try? JSONEncoder().encode(Cache(events: parsed, updated: .now)) {
            try? data.write(to: Self.cacheURL, options: .atomic)
        }
    }

    /// Subject names that appear in the schedule this academic year.
    var subjectNames: [String] {
        Array(Set(events.map(\.subject))).filter { !$0.isEmpty }.sorted()
    }
}

#if DEBUG
extension ScheduleLoader {
    /// Debug hook: `-scheduleLinkTest YES` runs link checks on typical inputs and prints the results.
    static func selfTest() async {
        let sample = """
        BEGIN:VCALENDAR
        BEGIN:VEVENT
        UID:test-1
        DTSTART;TZID=Europe/Moscow:\(Fmt.date(.now.addingTimeInterval(86400), "yyyyMMdd"))T093000
        DTEND;TZID=Europe/Moscow:\(Fmt.date(.now.addingTimeInterval(86400), "yyyyMMdd"))T105000
        SUMMARY:Экономика (рус) · Семинар · Иванов
        END:VEVENT
        END:VCALENDAR
        """
        func describe(_ r: Result<Loaded, Error>) -> String {
            switch r {
            case .success(let l): return "OK \(l.events.count) events / \(l.totalInFile) in file"
            case .failure(let e): return "FAIL \((e as? Failure).map { "\($0)" } ?? "\(e)")"
            }
        }
        let inputs = ["", "   ", "привет", "webcal://nonexistent-host-zachet.invalid/published/2/x",
                      "https://example.com/", "p139-caldav.icloud.com/published/2/definitely-not-a-real-calendar"]
        for input in inputs {
            let r: Result<Loaded, Error>
            do { r = .success(try await load(input)) } catch { r = .failure(error) }
            print("LINK TEST: \"\(input)\" → \(describe(r))")
        }
        var texts = [("sample", sample), ("empty calendar", "BEGIN:VCALENDAR\nEND:VCALENDAR"), ("html", "<html>nope</html>")]
        if let real = try? String(contentsOf: URL.documentsDirectory.appending(path: "test.ics"), encoding: .utf8) {
            texts.append(("Documents/test.ics", real))
        }
        for (name, text) in texts {
            let r: Result<Loaded, Error>
            do { r = .success(try parse(text)) } catch { r = .failure(error) }
            print("LINK TEST: parse \(name) → \(describe(r))")
        }
    }
}
#endif

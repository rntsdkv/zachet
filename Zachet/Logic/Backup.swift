import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Full copy of the user's data as one JSON file: subjects with attestations, formulas and grades,
/// tasks, schedule edits, custom events and settings. Import replaces everything.
///
/// Compatibility: new fields must be added as optionals, so files exported by older builds still import.
struct Backup: Codable {
    static let currentVersion = 1

    var version: Int
    var exportedAt: Date
    var subjects: [SubjectDTO]
    var tasks: [TaskDTO]
    var overrides: [OverrideDTO]
    var customEvents: [CustomEventDTO]
    var settings: SettingsDTO

    struct SubjectDTO: Codable {
        var id: String
        var name: String
        var colorHex: String
        var target: Double
        var rounding: String
        var createdAt: Date
        var studyModules: String
        var attestations: [AttestationDTO]
    }

    struct AttestationDTO: Codable {
        var number: Int
        var year: String
        var autoThreshold: Double?
        var courseWeight: String
        var elements: [ElementDTO]
    }

    struct ElementDTO: Codable {
        var name: String
        var weight: String
        var isGroup: Bool
        var isExam: Bool
        var order: Int
        var works: [WorkDTO]
    }

    struct WorkDTO: Codable {
        var id: String
        var title: String
        var deadline: Date?
        var maxScore: Double
        var score: Double?
        var coefficient: Double
        var status: String
        var blocking: String
        var threshold: Double
        var ceiling: Double
        var order: Int
        var linkedClassUID: String?
        var classLink: String?
    }

    struct TaskDTO: Codable {
        var title: String
        var notes: String
        var due: Date?
        var priority: Int
        var status: String
        var createdAt: Date
        var subjectID: String?
        var workID: String?
        var subtasks: [SubtaskDTO]
        var linkedClassUID: String?
        var classLink: String?
    }

    struct SubtaskDTO: Codable {
        var title: String
        var done: Bool
        var order: Int
    }

    struct OverrideDTO: Codable {
        var uid: String
        var cancelled: Bool
        var skipped: Bool
        var newStart: Date?
        var newEnd: Date?
        var tags: String
    }

    struct CustomEventDTO: Codable {
        var title: String
        var subjectName: String
        var kind: String
        var start: Date
        var end: Date
        var location: String
        var tags: String
    }

    struct SettingsDTO: Codable {
        var scheduleURL: String?
        var moduleOverride: Int
        var notificationsOn: Bool
        var hiddenSubjects: String
        var hiddenKinds: String
        var showDeadlines: Bool
    }

    enum Failure: LocalizedError {
        case newerVersion(Int)

        var errorDescription: String? {
            switch self {
            case .newerVersion(let v): "Файл сделан более новой версией приложения (формат \(v)). Обнови приложение."
            }
        }
    }
}

// MARK: - Export

extension Backup {
    @MainActor
    static func make(from context: ModelContext) throws -> Backup {
        let subjects = try context.fetch(FetchDescriptor<Subject>())
            .sorted { ($0.createdAt, $0.name) < ($1.createdAt, $1.name) }
        var subjectIDs: [PersistentIdentifier: String] = [:]
        var workIDs: [PersistentIdentifier: String] = [:]

        let subjectDTOs = subjects.enumerated().map { i, s in
            subjectIDs[s.persistentModelID] = "s\(i + 1)"
            return SubjectDTO(
                id: "s\(i + 1)", name: s.name, colorHex: s.colorHex, target: s.target, rounding: s.roundingRaw,
                createdAt: s.createdAt, studyModules: s.studyModulesRaw,
                attestations: s.sortedModules.map { m in
                    AttestationDTO(
                        number: m.number, year: m.year, autoThreshold: m.autoThreshold, courseWeight: m.courseWeightText,
                        elements: m.sortedComponents.map { c in
                            ElementDTO(
                                name: c.name, weight: c.weightText, isGroup: c.isGroup, isExam: c.isExam, order: c.order,
                                works: c.sortedAssignments.map { a in
                                    let id = "w\(workIDs.count + 1)"
                                    workIDs[a.persistentModelID] = id
                                    return WorkDTO(
                                        id: id, title: a.title, deadline: a.deadline, maxScore: a.maxScore, score: a.score,
                                        coefficient: a.coefficient, status: a.statusRaw, blocking: a.blockingRaw,
                                        threshold: a.threshold, ceiling: a.ceiling, order: a.order,
                                        linkedClassUID: a.linkedClassUID, classLink: a.classLinkRaw)
                                })
                        })
                })
        }

        let tasks = try context.fetch(FetchDescriptor<TaskItem>())
            .sorted { ($0.createdAt, $0.title) < ($1.createdAt, $1.title) }
            .map { t in
                TaskDTO(
                    title: t.title, notes: t.notes, due: t.due, priority: t.priority, status: t.statusRaw,
                    createdAt: t.createdAt,
                    subjectID: t.subject.flatMap { subjectIDs[$0.persistentModelID] },
                    workID: t.assignment.flatMap { workIDs[$0.persistentModelID] },
                    subtasks: t.sortedSubtasks.map { SubtaskDTO(title: $0.title, done: $0.done, order: $0.order) },
                    linkedClassUID: t.linkedClassUID, classLink: t.classLinkRaw)
            }

        let overrides = try context.fetch(FetchDescriptor<EventOverride>(sortBy: [SortDescriptor(\.uid)]))
            .map { OverrideDTO(uid: $0.uid, cancelled: $0.cancelled, skipped: $0.skipped,
                               newStart: $0.newStart, newEnd: $0.newEnd, tags: $0.tagsRaw) }

        let events = try context.fetch(FetchDescriptor<CustomEvent>(sortBy: [SortDescriptor(\.start)]))
            .map { CustomEventDTO(title: $0.title, subjectName: $0.subjectName, kind: $0.kindRaw,
                                  start: $0.start, end: $0.end, location: $0.location, tags: $0.tagsRaw) }

        let d = UserDefaults.standard
        let settings = SettingsDTO(
            scheduleURL: d.string(forKey: "scheduleURL"),
            moduleOverride: d.integer(forKey: "moduleOverride"),
            notificationsOn: d.object(forKey: "notificationsOn") as? Bool ?? true,
            hiddenSubjects: d.string(forKey: "hiddenSubjects") ?? "",
            hiddenKinds: d.string(forKey: "hiddenKinds") ?? "",
            showDeadlines: d.object(forKey: "showDeadlines") as? Bool ?? true)

        return Backup(version: currentVersion, exportedAt: .now, subjects: subjectDTOs, tasks: tasks,
                      overrides: overrides, customEvents: events, settings: settings)
    }

    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var c = encoder.singleValueContainer()
            try c.encode(Self.dateFormatter.string(from: date))
        }
        return try encoder.encode(self)
    }

    static func decode(_ data: Data) throws -> Backup {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let c = try decoder.singleValueContainer()
            let s = try c.decode(String.self)
            if let d = dateFormatter.date(from: s) ?? ISO8601DateFormatter().date(from: s) { return d }
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "Непонятная дата: \(s)")
        }
        let backup = try decoder.decode(Backup.self, from: data)
        if backup.version > currentVersion { throw Failure.newerVersion(backup.version) }
        return backup
    }

    private static let dateFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
}

// MARK: - Import

extension Backup {
    /// Deletes all current data and inserts the backup.
    @MainActor
    func restore(into context: ModelContext) throws {
        for s in try context.fetch(FetchDescriptor<Subject>()) { context.delete(s) }
        for t in try context.fetch(FetchDescriptor<TaskItem>()) { context.delete(t) }
        for o in try context.fetch(FetchDescriptor<EventOverride>()) { context.delete(o) }
        for e in try context.fetch(FetchDescriptor<CustomEvent>()) { context.delete(e) }
        // Save before inserting, so unique override UIDs don't collide with the deleted rows.
        try context.save()

        var subjectByID: [String: Subject] = [:]
        var workByID: [String: Assignment] = [:]

        for dto in subjects {
            let s = Subject(name: dto.name, colorHex: dto.colorHex, target: dto.target)
            s.roundingRaw = dto.rounding
            s.createdAt = dto.createdAt
            s.studyModulesRaw = dto.studyModules
            context.insert(s)
            subjectByID[dto.id] = s

            for att in dto.attestations {
                let m = Module(number: att.number, year: att.year, autoThreshold: att.autoThreshold)
                m.courseWeightText = att.courseWeight
                context.insert(m)
                m.subject = s

                for el in att.elements {
                    let c = GradeComponent(name: el.name, weightText: el.weight, isGroup: el.isGroup,
                                           isExam: el.isExam, order: el.order)
                    context.insert(c)
                    c.module = m

                    for w in el.works {
                        let a = Assignment(title: w.title, order: w.order, deadline: w.deadline, maxScore: w.maxScore)
                        a.score = w.score
                        a.coefficient = w.coefficient
                        a.statusRaw = w.status
                        a.blockingRaw = w.blocking
                        a.threshold = w.threshold
                        a.ceiling = w.ceiling
                        a.linkedClassUID = w.linkedClassUID
                        if let link = w.classLink { a.classLinkRaw = link }
                        context.insert(a)
                        a.component = c
                        workByID[w.id] = a
                    }
                }
            }
        }

        for dto in tasks {
            let t = TaskItem(title: dto.title, due: dto.due)
            t.notes = dto.notes
            t.priority = dto.priority
            t.statusRaw = dto.status
            t.createdAt = dto.createdAt
            t.linkedClassUID = dto.linkedClassUID
            if let link = dto.classLink { t.classLinkRaw = link }
            context.insert(t)
            t.subject = dto.subjectID.flatMap { subjectByID[$0] }
            t.assignment = dto.workID.flatMap { workByID[$0] }
            for st in dto.subtasks {
                let sub = Subtask(title: st.title, order: st.order)
                sub.done = st.done
                context.insert(sub)
                sub.task = t
            }
        }

        for dto in overrides {
            let o = EventOverride(uid: dto.uid)
            o.cancelled = dto.cancelled
            o.skipped = dto.skipped
            o.newStart = dto.newStart
            o.newEnd = dto.newEnd
            o.tagsRaw = dto.tags
            context.insert(o)
        }

        for dto in customEvents {
            let e = CustomEvent(title: dto.title, subjectName: dto.subjectName, start: dto.start, end: dto.end)
            e.kindRaw = dto.kind
            e.location = dto.location
            e.tagsRaw = dto.tags
            context.insert(e)
        }

        try context.save()

        let d = UserDefaults.standard
        d.set(true, forKey: "didSeed")
        d.set(settings.moduleOverride, forKey: "moduleOverride")
        d.set(settings.notificationsOn, forKey: "notificationsOn")
        d.set(settings.hiddenSubjects, forKey: "hiddenSubjects")
        d.set(settings.hiddenKinds, forKey: "hiddenKinds")
        d.set(settings.showDeadlines, forKey: "showDeadlines")
    }

    /// «4 предмета · 7 аттестаций · 23 оценки · 12 задач» — shown before replacing data.
    var summary: String {
        let attestations = subjects.reduce(0) { $0 + $1.attestations.count }
        let grades = subjects.flatMap(\.attestations).flatMap(\.elements).flatMap(\.works)
            .filter { $0.status == SubmitStatus.failed.rawValue || $0.score != nil }.count
        return [
            Plural.ru(subjects.count, "предмет", "предмета", "предметов"),
            Plural.ru(attestations, "аттестация", "аттестации", "аттестаций"),
            Plural.ru(grades, "оценка", "оценки", "оценок"),
            Plural.ru(tasks.count, "задача", "задачи", "задач"),
        ].joined(separator: " · ")
    }

    static var fileName: String { "Зачёт \(Fmt.date(.now, "yyyy-MM-dd HH-mm"))" }
}

/// Wrapper for `.fileExporter`.
struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }

    var data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

#if DEBUG
extension Backup {
    /// Debug hook: `-backupSelfTest YES` exports, restores and exports again, then prints whether both files match.
    @MainActor
    static func selfTest(context: ModelContext) {
        do {
            let first = try make(from: context)
            let firstData = try first.encoded()
            try decode(firstData).restore(into: context)
            var second = try make(from: context)
            second.exportedAt = first.exportedAt
            let same = try firstData == second.encoded()
            print("BACKUP SELF-TEST: \(same ? "OK" : "MISMATCH") — \(first.summary), \(firstData.count) bytes")
            if !same {
                try? second.encoded().write(to: URL.documentsDirectory.appending(path: "second.json"))
                try? firstData.write(to: URL.documentsDirectory.appending(path: "first.json"))
            }
        } catch {
            print("BACKUP SELF-TEST: ERROR \(error)")
        }
    }
}
#endif

import Foundation
import SwiftData

// MARK: - Enums

/// Rounding is always arithmetic; teachers differ only in where «удовлетворительно» (4) starts.
/// Raw values are kept from the first version so stored subjects keep their setting.
enum Rounding: String, CaseIterable, Identifiable {
    case passFrom35 = "arithmetic"
    case passFrom4 = "strict"

    static let passGrade = 4

    var id: String { rawValue }

    var title: String {
        switch self {
        case .passFrom35: "4 ставится от 3.5"
        case .passFrom4: "4 ставится от 4.0"
        }
    }

    /// Integer grade that goes into the record book.
    func grade(_ raw: Double) -> Int {
        let rounded = Int((raw + 0.5 + 1e-9).rounded(.down))
        if self == .passFrom4 && raw < Double(Self.passGrade) - 1e-9 {
            return min(rounded, Self.passGrade - 1)
        }
        return rounded
    }

    /// Minimal raw score that rounds to `target`.
    func rawNeeded(for target: Double) -> Double {
        if self == .passFrom4 && Int(target) == Self.passGrade { return target }
        return target - 0.5
    }
}

enum SubmitStatus: String, CaseIterable, Identifiable {
    case pending, awaiting, passed, failed, late

    var id: String { rawValue }

    var title: String {
        switch self {
        case .pending: "Не сдано"
        case .awaiting: "Сдал, жду оценку"
        case .passed: "Сдал"
        case .failed: "Не сдал"
        case .late: "Сдал после дедлайна"
        }
    }

    var icon: String {
        switch self {
        case .pending: "circle"
        case .awaiting: "clock.badge.checkmark"
        case .passed: "checkmark.circle.fill"
        case .failed: "xmark.circle.fill"
        case .late: "clock.arrow.circlepath"
        }
    }

    var isOpen: Bool { self == .pending || self == .awaiting }
}

enum Blocking: String, CaseIterable, Identifiable {
    case none, semi, block

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: "Не блок"
        case .semi: "Полублок"
        case .block: "Блок"
        }
    }
}

enum TaskStatus: String, CaseIterable, Identifiable {
    case todo, inProgress, awaitingGrade, done

    var id: String { rawValue }

    var title: String {
        switch self {
        case .todo: "К выполнению"
        case .inProgress: "В работе"
        case .awaitingGrade: "Сдано, жду оценку"
        case .done: "Готово"
        }
    }
}

enum EventTag: String, CaseIterable, Identifiable, Codable {
    case attendance, submission, test, defense, quiz

    var id: String { rawValue }

    var title: String {
        switch self {
        case .submission: "Сдача работы"
        case .test: "Контрольная"
        case .defense: "Защита"
        case .quiz: "Квиз"
        case .attendance: "Обязательно прийти"
        }
    }

    var icon: String {
        switch self {
        case .submission: "tray.and.arrow.up"
        case .test: "list.clipboard"
        case .defense: "person.wave.2"
        case .quiz: "questionmark.circle"
        case .attendance: "exclamationmark.circle"
        }
    }

    static func parse(_ raw: String) -> [EventTag] {
        raw.split(separator: ",").compactMap { EventTag(rawValue: String($0)) }
    }

    static func serialize(_ tags: [EventTag]) -> String {
        tags.map(\.rawValue).joined(separator: ",")
    }
}

/// How a deadline linked to a class is placed.
enum ClassLink: String, CaseIterable, Identifiable {
    /// Hand in at the class itself.
    case atStart = "start"
    /// Must be done the evening before the class (23:59).
    case dayBefore = "eve"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .atStart: "На паре"
        case .dayBefore: "Накануне"
        }
    }

    func deadline(forClassAt start: Date) -> Date {
        switch self {
        case .atStart:
            return start
        case .dayBefore:
            let cal = Calendar.ru
            let prev = cal.date(byAdding: .day, value: -1, to: start)!
            return cal.date(bySettingHour: 23, minute: 59, second: 0, of: prev)!
        }
    }
}

// MARK: - Grading

@Model
final class Subject {
    var name: String
    var colorHex: String
    var target: Double
    var roundingRaw: String
    var createdAt: Date
    /// Modules the subject is taught in, e.g. "1,2,3". Empty = not set.
    var studyModulesRaw: String = ""

    @Relationship(deleteRule: .cascade, inverse: \Module.subject)
    var modules: [Module] = []

    @Relationship(deleteRule: .nullify, inverse: \TaskItem.subject)
    var tasks: [TaskItem] = []

    init(name: String, colorHex: String, target: Double = 4, rounding: Rounding = .passFrom35) {
        self.name = name
        self.colorHex = colorHex
        self.target = target
        self.roundingRaw = rounding.rawValue
        self.createdAt = .now
    }

    var rounding: Rounding {
        get { Rounding(rawValue: roundingRaw) ?? .passFrom35 }
        set { roundingRaw = newValue.rawValue }
    }

    var sortedModules: [Module] {
        modules.sorted { ($0.year, $0.number) < ($1.year, $1.number) }
    }

    var studyModules: Set<Int> {
        get { Set(studyModulesRaw.split(separator: ",").compactMap { Int($0) }) }
        set { studyModulesRaw = newValue.sorted().map(String.init).joined(separator: ",") }
    }
}

@Model
final class Module {
    var number: Int
    var year: String
    var autoThreshold: Double?
    var courseWeightText: String
    var subject: Subject?

    @Relationship(deleteRule: .cascade, inverse: \GradeComponent.module)
    var components: [GradeComponent] = []

    init(number: Int, year: String, autoThreshold: Double? = nil) {
        self.number = number
        self.year = year
        self.autoThreshold = autoThreshold
        self.courseWeightText = ""
    }

    var sortedComponents: [GradeComponent] {
        components.sorted { $0.order < $1.order }
    }

    var title: String { "Аттестация в \(number) модуле" }
}

@Model
final class GradeComponent {
    var name: String
    var weightText: String
    var isGroup: Bool
    var isExam: Bool
    var order: Int
    var module: Module?

    @Relationship(deleteRule: .cascade, inverse: \Assignment.component)
    var assignments: [Assignment] = []

    init(name: String, weightText: String, isGroup: Bool = false, isExam: Bool = false, order: Int) {
        self.name = name
        self.weightText = weightText
        self.isGroup = isGroup
        self.isExam = isExam
        self.order = order
    }

    var weight: Double { WeightParser.parse(weightText) ?? 0 }

    var sortedAssignments: [Assignment] {
        assignments.sorted { $0.order < $1.order }
    }
}

@Model
final class Assignment {
    var title: String
    var deadline: Date?
    var maxScore: Double
    var score: Double?
    var coefficient: Double
    var statusRaw: String
    var blockingRaw: String
    var threshold: Double
    var ceiling: Double
    var order: Int
    var component: GradeComponent?
    /// Class from the schedule the deadline follows (event UID). `deadline` is kept in sync by `DeadlineLink`.
    var linkedClassUID: String? = nil
    var classLinkRaw: String = ClassLink.atStart.rawValue

    @Relationship(deleteRule: .nullify, inverse: \TaskItem.assignment)
    var tasks: [TaskItem] = []

    init(title: String, order: Int, deadline: Date? = nil, maxScore: Double = 10) {
        self.title = title
        self.order = order
        self.deadline = deadline
        self.maxScore = maxScore
        self.coefficient = 1
        self.statusRaw = SubmitStatus.pending.rawValue
        self.blockingRaw = Blocking.none.rawValue
        self.threshold = 4
        self.ceiling = 5
    }

    var status: SubmitStatus {
        get { SubmitStatus(rawValue: statusRaw) ?? .pending }
        set { statusRaw = newValue.rawValue }
    }

    var blocking: Blocking {
        get { Blocking(rawValue: blockingRaw) ?? .none }
        set { blockingRaw = newValue.rawValue }
    }

    /// Score converted to the 10-point scale, with the late coefficient applied. `nil` = not graded yet.
    var normalizedValue: Double? {
        switch status {
        case .failed: return 0
        case .passed, .late:
            guard let score, maxScore > 0 else { return nil }
            let base = score / maxScore * 10
            return status == .late ? base * coefficient : base
        case .pending, .awaiting: return nil
        }
    }

    var isOverdue: Bool {
        guard let deadline else { return false }
        return status.isOpen && deadline < .now
    }

    var subject: Subject? { component?.module?.subject }
    var module: Module? { component?.module }
}

// MARK: - Tasks

@Model
final class TaskItem {
    var title: String
    var notes: String
    var due: Date?
    var priority: Int
    var statusRaw: String
    var createdAt: Date
    var subject: Subject?
    var assignment: Assignment?
    /// Class from the schedule the due date follows (event UID). `due` is kept in sync by `DeadlineLink`.
    var linkedClassUID: String? = nil
    var classLinkRaw: String = ClassLink.atStart.rawValue

    @Relationship(deleteRule: .cascade, inverse: \Subtask.task)
    var subtasks: [Subtask] = []

    init(title: String = "", due: Date? = nil, subject: Subject? = nil) {
        self.title = title
        self.notes = ""
        self.due = due
        self.priority = 1
        self.statusRaw = TaskStatus.todo.rawValue
        self.createdAt = .now
        self.subject = subject
    }

    var status: TaskStatus {
        get { TaskStatus(rawValue: statusRaw) ?? .todo }
        set { statusRaw = newValue.rawValue }
    }

    var isDone: Bool { status == .done }

    /// A task that repeats its work's deadline and class link (e.g. created from the work) is shown and reminded
    /// through the work. A task with its own date or class link is a separate item.
    var duplicatesWork: Bool {
        guard let a = assignment else { return false }
        return a.deadline == due && a.linkedClassUID == linkedClassUID
    }

    var sortedSubtasks: [Subtask] { subtasks.sorted { $0.order < $1.order } }
}

@Model
final class Subtask {
    var title: String
    var done: Bool
    var order: Int
    var task: TaskItem?

    init(title: String, order: Int) {
        self.title = title
        self.done = false
        self.order = order
    }
}

// MARK: - Calendar

/// User edits on top of the subscribed schedule, keyed by the event UID so they survive refreshes.
@Model
final class EventOverride {
    @Attribute(.unique) var uid: String
    var cancelled: Bool
    /// The class happens, but I'm not going.
    var skipped: Bool = false
    var newStart: Date?
    var newEnd: Date?
    var tagsRaw: String

    init(uid: String) {
        self.uid = uid
        self.cancelled = false
        self.tagsRaw = ""
    }

    var tags: [EventTag] {
        get { EventTag.parse(tagsRaw) }
        set { tagsRaw = EventTag.serialize(newValue) }
    }
}

@Model
final class CustomEvent {
    var title: String
    var subjectName: String
    var kindRaw: String
    var start: Date
    var end: Date
    var location: String
    var tagsRaw: String

    init(title: String, subjectName: String = "", kind: ClassKind = .consultation, start: Date, end: Date) {
        self.title = title
        self.subjectName = subjectName
        self.kindRaw = kind.rawValue
        self.start = start
        self.end = end
        self.location = ""
        self.tagsRaw = ""
    }

    var kind: ClassKind {
        get { ClassKind(rawValue: kindRaw) ?? .other }
        set { kindRaw = newValue.rawValue }
    }

    var tags: [EventTag] {
        get { EventTag.parse(tagsRaw) }
        set { tagsRaw = EventTag.serialize(newValue) }
    }
}

enum AppSchema {
    static let models: [any PersistentModel.Type] = [
        Subject.self, Module.self, GradeComponent.self, Assignment.self,
        TaskItem.self, Subtask.self, EventOverride.self, CustomEvent.self,
    ]
}

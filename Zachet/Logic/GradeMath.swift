import Foundation

enum WeightParser {
    /// Accepts `0.2`, `0,2`, `7/15`, `20%`.
    static func parse(_ text: String) -> Double? {
        let s = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard !s.isEmpty else { return nil }
        if s.hasSuffix("%") {
            return Double(s.dropLast().trimmingCharacters(in: .whitespaces)).map { $0 / 100 }
        }
        if let slash = s.firstIndex(of: "/") {
            guard let a = Double(s[..<slash].trimmingCharacters(in: .whitespaces)),
                  let b = Double(s[s.index(after: slash)...].trimmingCharacters(in: .whitespaces)), b != 0
            else { return nil }
            return a / b
        }
        return Double(s)
    }
}

enum Need: Equatable {
    /// Target is reached no matter what happens with the remaining work.
    case achieved
    /// Remaining non-blocking work can be zero, but blocking work must still pass its threshold.
    case onlyBlocking
    /// Minimal uniform score (10-point scale) for every remaining piece of work.
    case score(Double)
    case impossible(String)
}

struct ModuleReport {
    struct Item {
        let assignment: Assignment?
        let componentName: String
        let weight: Double
        let value: Double?
        let blocking: Blocking
        let threshold: Double
        let ceiling: Double
        let isExam: Bool
    }

    enum AutoState: Equatable {
        case notConfigured
        case achieved
        case possible(Need)
        case impossible
        case examTaken
    }

    let items: [Item]
    let rawWeightSum: Double
    let rounding: Rounding
    var autoState: AutoState = .notConfigured
    var autoThreshold: Double?

    var hasWeightWarning: Bool { !items.isEmpty && abs(rawWeightSum - 1) > 0.005 }

    var known: Double { items.reduce(0) { $0 + ($1.value ?? 0) * $1.weight } }
    var gradedWeight: Double { items.filter { $0.value != nil }.reduce(0) { $0 + $1.weight } }
    var remaining: [Item] { items.filter { $0.value == nil } }

    var failedBlocks: [Item] {
        items.filter { $0.blocking == .block && ($0.value ?? .infinity) < $0.threshold - 1e-9 }
    }

    var semiCap: Double? {
        items.filter { $0.blocking == .semi && ($0.value ?? .infinity) < $0.threshold - 1e-9 }
            .map(\.ceiling).min()
    }

    private func capped(_ x: Double) -> Double { min(x, semiCap ?? .infinity) }

    var current: Double? { gradedWeight > 0 ? capped(known / gradedWeight) : nil }
    var guaranteed: Double { capped(known) }
    var maximum: Double { capped(known + remaining.reduce(0) { $0 + $1.weight } * 10) }

    var isFailed: Bool { !failedBlocks.isEmpty }

    func need(target: Double) -> Need {
        if isFailed { return .impossible("Провален блокирующий элемент") }
        if let cap = semiCap, Double(rounding.grade(cap)) < target {
            return .impossible("Полублок: итог не выше \(Fmt.num(cap))")
        }
        return solve(goal: rounding.rawNeeded(for: target))
    }

    /// Minimal uniform score `x` on remaining work such that the module total reaches `goal`.
    /// Blocking work is assumed to get at least its threshold.
    func solve(goal: Double) -> Need {
        let goal = goal - 1e-9
        let rest = remaining
        if rest.isEmpty {
            return known >= goal ? .achieved : .impossible("Всё оценено, цель не достигнута")
        }
        func total(_ x: Double) -> Double {
            known + rest.reduce(0) { $0 + $1.weight * max(x, $1.blocking == .none ? 0 : $1.threshold) }
        }
        let hasBlocking = rest.contains { $0.blocking != .none }
        if total(0) >= goal { return hasBlocking ? .onlyBlocking : .achieved }
        if total(10) < goal { return .impossible("Даже 10 за всё оставшееся не хватит") }
        var lo = 0.0, hi = 10.0
        for _ in 0..<40 {
            let mid = (lo + hi) / 2
            if total(mid) >= goal { hi = mid } else { lo = mid }
        }
        return .score(hi)
    }

    // MARK: Building

    static func build(_ module: Module, rounding: Rounding) -> ModuleReport {
        let comps = module.sortedComponents
        var full = makeReport(comps, rounding: rounding)
        guard let threshold = module.autoThreshold, comps.contains(where: \.isExam) else { return full }

        let examItems = full.items.filter(\.isExam)
        var accumulated = makeReport(comps.filter { !$0.isExam }, rounding: rounding)
        accumulated.autoThreshold = threshold
        full.autoThreshold = threshold

        if examItems.contains(where: { $0.value != nil }) {
            full.autoState = .examTaken
            return full
        }
        if !accumulated.isFailed && accumulated.guaranteed >= threshold - 1e-9 {
            accumulated.autoState = .achieved
            return accumulated
        }
        let need = accumulated.isFailed ? .impossible("Провален блок") : accumulated.solve(goal: threshold)
        if case .impossible = need {
            full.autoState = .impossible
        } else {
            full.autoState = .possible(need)
        }
        return full
    }

    private static func makeReport(_ comps: [GradeComponent], rounding: Rounding) -> ModuleReport {
        let sum = comps.reduce(0) { $0 + max($1.weight, 0) }
        var items: [Item] = []
        if sum > 0 {
            for c in comps {
                let w = max(c.weight, 0) / sum
                let works = c.sortedAssignments
                if works.isEmpty {
                    items.append(Item(assignment: nil, componentName: c.name, weight: w, value: nil,
                                      blocking: .none, threshold: 0, ceiling: 10, isExam: c.isExam))
                } else {
                    for a in works {
                        items.append(Item(assignment: a, componentName: c.name, weight: w / Double(works.count),
                                          value: a.normalizedValue, blocking: a.blocking,
                                          threshold: a.threshold, ceiling: a.ceiling, isExam: c.isExam))
                    }
                }
            }
        }
        return ModuleReport(items: items, rawWeightSum: sum, rounding: rounding)
    }
}

// MARK: - Subject level

struct Risk: Identifiable {
    enum Level { case warning, danger }
    let id = UUID()
    let subject: Subject
    let module: Module?
    let text: String
    let level: Level
}

enum GradeInsights {
    static func report(_ module: Module) -> ModuleReport {
        ModuleReport.build(module, rounding: module.subject?.rounding ?? .passFrom35)
    }

    /// Whether the subject is taught in the current module (falls back to «attested this module» if duration isn't set).
    static func isStudiedNow(_ subject: Subject) -> Bool {
        let current = AcademicCalendar.currentModule
        if !subject.studyModules.isEmpty { return subject.studyModules.contains(current) }
        return subject.modules.contains { $0.year == AcademicCalendar.yearLabel() && $0.number == current }
    }

    /// The attestation that matters right now: this module's, or the nearest upcoming one for a subject taught now.
    static func activeAttestation(of subject: Subject) -> Module? {
        let current = AcademicCalendar.currentModule
        let thisYear = subject.modules
            .filter { $0.year == AcademicCalendar.yearLabel() }
            .sorted { $0.number < $1.number }
        if let now = thisYear.first(where: { $0.number == current }) { return now }
        guard isStudiedNow(subject) else { return nil }
        return thisYear.first { $0.number > current }
    }

    /// Weighted course total if every module of this year has a course weight.
    static func courseTotal(_ subject: Subject) -> Double? {
        let modules = subject.sortedModules.filter { $0.year == AcademicCalendar.yearLabel() }
        guard modules.count > 1 else { return nil }
        var sum = 0.0, weights = 0.0
        for m in modules {
            guard let w = WeightParser.parse(m.courseWeightText) else { return nil }
            guard let cur = report(m).current else { continue }
            sum += cur * w
            weights += w
        }
        return weights > 0 ? sum / weights : nil
    }

    static func risks(_ subjects: [Subject]) -> [Risk] {
        var result: [Risk] = []
        let soon = Date.now.addingTimeInterval(3 * 24 * 3600)
        for s in subjects {
            guard let m = activeAttestation(of: s) else { continue }
            let r = report(m)
            switch r.need(target: s.target) {
            case .impossible(let why):
                result.append(Risk(subject: s, module: m, text: "Цель \(Fmt.num(s.target)) недостижима: \(why.lowercased())", level: .danger))
            case .score(let x) where x > 7:
                result.append(Risk(subject: s, module: m, text: "Для \(Fmt.num(s.target)) нужно по \(Fmt.need(x)) за оставшееся", level: .warning))
            default:
                break
            }
            for item in r.items where item.blocking != .none {
                guard let a = item.assignment, a.status.isOpen, let d = a.deadline else { continue }
                if d < .now {
                    result.append(Risk(subject: s, module: m, text: "Просрочен \(a.blocking.title.lowercased()): \(a.title)", level: .danger))
                } else if d < soon {
                    result.append(Risk(subject: s, module: m, text: "\(a.blocking.title) «\(a.title)» — \(Fmt.relative(d))", level: .warning))
                }
            }
        }
        return result.sorted { ($0.level == .danger ? 0 : 1) < ($1.level == .danger ? 0 : 1) }
    }
}

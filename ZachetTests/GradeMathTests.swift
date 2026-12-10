import Testing
import Foundation
import SwiftData
@testable import Zachet

// MARK: - Fixture

/// Синтетические данные: реальных предметов, оценок и людей здесь нет.
private struct ComponentSpec {
    var name: String = "Элемент"
    var weight: String
    var isExam: Bool = false
    var works: [WorkSpec] = []
}

private struct WorkSpec {
    var title: String?
    var score: Double?
    var max: Double = 10
    var status: SubmitStatus = .passed
    var coefficient: Double = 1
    var blocking: Blocking = .none
    var threshold: Double = 4
    var ceiling: Double = 5
}

private struct Fixture {
    let container: ModelContainer
    let module: Module
}

private func fixture(autoThreshold: Double? = nil, components: [ComponentSpec]) throws -> Fixture {
    let container = try ModelContainer(
        for: Subject.self, Module.self, GradeComponent.self, Assignment.self,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true)
    )
    let context = ModelContext(container)

    let subject = Subject(name: "Тестовый предмет", colorHex: "#FFFFFF", target: 4, rounding: .passFrom35)
    let module = Module(number: 1, year: "2026/2027", autoThreshold: autoThreshold)
    context.insert(subject)
    context.insert(module)
    module.subject = subject

    for (ci, c) in components.enumerated() {
        let comp = GradeComponent(name: c.name, weightText: c.weight, isExam: c.isExam, order: ci)
        context.insert(comp)
        comp.module = module
        for (ai, w) in c.works.enumerated() {
            let a = Assignment(title: w.title ?? "Работа \(ai + 1)", order: ai, maxScore: w.max)
            context.insert(a)
            a.component = comp
            a.status = w.status
            a.score = w.score
            a.coefficient = w.coefficient
            a.blocking = w.blocking
            a.threshold = w.threshold
            a.ceiling = w.ceiling
        }
    }
    try context.save()
    return Fixture(container: container, module: module)
}

private func report(_ f: Fixture) -> ModuleReport {
    ModuleReport.build(f.module, rounding: .passFrom35)
}

// MARK: - Формула: веса

@Suite("Веса формулы")
struct WeightTests {
    @Test("Вес понимается в записи 0.2 / 0,2 / 7/15 / 20%")
    func parse() {
        #expect(WeightParser.parse("0.2") == 0.2)
        #expect(WeightParser.parse("0,2") == 0.2)
        #expect(WeightParser.parse("7/15") == 7.0 / 15.0)
        #expect(WeightParser.parse(" 20 % ") == 0.2)
        #expect(WeightParser.parse("abc") == nil)
        #expect(WeightParser.parse("1/0") == nil)
        #expect(WeightParser.parse("") == nil)
    }

    @Test("Если сумма весов ≠ 1, веса нормируются")
    func normalization() throws {
        // 1 : 3 → 0.25 : 0.75
        let f = try fixture(components: [
            ComponentSpec(weight: "1", works: [WorkSpec(score: 10)]),
            ComponentSpec(weight: "3", works: [WorkSpec(score: 5)]),
        ])
        let r = report(f)
        #expect(r.hasWeightWarning) // raw sum = 4 ≠ 1
        // current = 0.25·10 + 0.75·5 = 6.25
        #expect(r.current.map { abs($0 - 6.25) < 1e-9 } == true)
    }

    @Test("Предупреждение о сумме весов показывается только когда сумма ≠ 1")
    func warning() throws {
        let ok = try fixture(components: [
            ComponentSpec(weight: "0.5", works: [WorkSpec(score: 8)]),
            ComponentSpec(weight: "0.5", works: [WorkSpec(score: 8)]),
        ])
        #expect(!report(ok).hasWeightWarning)

        let bad = try fixture(components: [
            ComponentSpec(weight: "0.5", works: [WorkSpec(score: 8)]),
            ComponentSpec(weight: "0.2", works: [WorkSpec(score: 8)]),
        ])
        #expect(report(bad).hasWeightWarning)
    }

    @Test("Группа работ считается средним по группе")
    func groupAverage() throws {
        let f = try fixture(components: [
            ComponentSpec(weight: "1", works: [WorkSpec(score: 8), WorkSpec(score: 10)]),
        ])
        #expect(report(f).current == 9)
    }

    @Test("Балл пересчитывается в 10-балльную: 45 из 60 → 7.5")
    func rescale() throws {
        let f = try fixture(components: [
            ComponentSpec(weight: "1", works: [WorkSpec(score: 45, max: 60)]),
        ])
        #expect(report(f).current == 7.5)
    }

    @Test("«Сдал после дедлайна» умножает балл на коэффициент")
    func lateCoefficient() throws {
        let f = try fixture(components: [
            ComponentSpec(weight: "1", works: [WorkSpec(score: 8, status: .late, coefficient: 0.8)]),
        ])
        // 8/10·10·0.8 = 6.4
        #expect(report(f).current == 6.4)
    }

    @Test("«Сдал, жду оценку» не участвует в текущей, но входит в максимум")
    func awaitingExcluded() throws {
        let f = try fixture(components: [
            ComponentSpec(weight: "0.5", works: [WorkSpec(status: .awaiting)]),
            ComponentSpec(weight: "0.5", works: [WorkSpec(score: 8)]),
        ])
        let r = report(f)
        // current — только по оценённой половине: 8
        #expect(r.current == 8)
        // guaranteed — за ожидаемую оценку считается 0
        #expect(r.guaranteed == 4)
        // maximum — туда может прийти 10
        #expect(r.maximum == 9)
    }
}

// MARK: - Прогноз

@Suite("Прогноз")
struct ForecastTests {
    private func scenario() throws -> ModuleReport {
        // 0.6 оценён на 7, 0.4 ещё не сдан
        report(try fixture(components: [
            ComponentSpec(weight: "0.6", works: [WorkSpec(score: 7)]),
            ComponentSpec(weight: "0.4"),
        ]))
    }

    @Test("Текущая, гарантированная и максимум")
    func threeNumbers() throws {
        let r = try scenario()
        #expect(r.current.map { abs($0 - 7) < 1e-9 } == true)
        #expect(r.guaranteed == 4.2)
        #expect(r.maximum == 8.2)
    }

    @Test("Нужно на 8 → 8.25 на каждую оставшуюся работу")
    func needForEight() throws {
        guard case .score(let x) = try scenario().need(target: 8) else {
            Issue.record("ожидался .score"); return
        }
        #expect(abs(x - 8.25) < 0.01)
    }

    @Test("Цель уже закрыта, если гарантированная её даёт")
    func achieved() throws {
        #expect(try scenario().need(target: 4) == .achieved)
    }

    @Test("Недостижимо, если даже 10 везде не хватает")
    func impossible() throws {
        guard case .impossible = try scenario().need(target: 10) else {
            Issue.record("ожидался .impossible"); return
        }
    }

    @Test("Нужно на 4/6/8 с учётом округления: цель 4 = сырых 3.5")
    func roundingBoundary() throws {
        // Единственный элемент, пока не оценён. Чтобы получить 4, хватит сырых 3.5.
        let f = try fixture(components: [ComponentSpec(weight: "1")])
        guard case .score(let x) = report(f).need(target: 4) else {
            Issue.record("ожидался .score"); return
        }
        #expect(abs(x - 3.5) < 0.01)
    }

    @Test("Только блокиры: можно получить 0 за всё обычное, но блок обязан пройти порог")
    func onlyBlocking() throws {
        let f = try fixture(components: [
            ComponentSpec(weight: "1", works: [
                WorkSpec(score: 4),
                WorkSpec(status: .pending, blocking: .block, threshold: 4),
            ]),
        ])
        let r = report(f)
        // known = 0.5·4 = 2; блок ещё не сдан → на 4 (сырых 3.5) хватает порога блока
        #expect(r.need(target: 4) == .onlyBlocking)
        // но если блок провален — цель недостижима
        #expect(r.failedBlocks.isEmpty)
    }

    @Test("Проваленный блок: предмет не закрыт, прогноз impossible")
    func failedBlock() throws {
        let f = try fixture(components: [
            ComponentSpec(weight: "1", works: [
                WorkSpec(score: 4),
                WorkSpec(score: 3, status: .passed, blocking: .block, threshold: 4),
            ]),
        ])
        let r = report(f)
        #expect(r.isFailed)
        #expect(r.failedBlocks.count == 1)
        guard case .impossible = r.need(target: 4) else {
            Issue.record("ожидался .impossible"); return
        }
    }

    @Test("Полублок режет и текущую, и максимум потолком")
    func semiCap() throws {
        let f = try fixture(components: [
            ComponentSpec(weight: "0.5", works: [WorkSpec(score: 2, blocking: .semi, threshold: 3, ceiling: 5)]),
            ComponentSpec(weight: "0.5", works: [WorkSpec(score: 10)]),
        ])
        let r = report(f)
        // без потолка было бы 6
        #expect(r.current == 5)
        #expect(r.guaranteed == 5)
        #expect(r.maximum == 5)
        // шестьерка полублоком запрещена
        #expect(try { guard case .impossible = r.need(target: 6) else { return false }; return true }())
        // а пятёрка достижима
        #expect(try { guard case .achieved = r.need(target: 5) else { return false }; return true }())
    }
}

// MARK: - Автомат

@Suite("Автомат")
struct AutoTests {
    @Test("Накоп без экзамена ≥ порога → экзамен не нужен")
    func achieved() throws {
        let f = try fixture(autoThreshold: 7, components: [
            ComponentSpec(name: "Работы", weight: "0.5", works: [WorkSpec(score: 9)]),
            ComponentSpec(name: "Экзамен", weight: "0.5", isExam: true),
        ])
        let r = report(f)
        #expect(r.autoState == .achieved)
        // экзамен исключён из расчёта
        #expect(r.maximum == 9)
    }

    @Test("Автомат близко → сколько нужно на накоп")
    func possible() throws {
        let f = try fixture(autoThreshold: 7, components: [
            ComponentSpec(name: "Работы", weight: "0.5"),
            ComponentSpec(name: "Экзамен", weight: "0.5", isExam: true),
        ])
        guard case .possible(.score(let x)) = report(f).autoState else {
            Issue.record("ожидался .possible(.score)"); return
        }
        // накоп — единственный неэкзаменационный элемент, нормализуется к весу 1
        #expect(abs(x - 7) < 0.01)
    }

    @Test("Экзамен уже сдан — автомат не обсуждается")
    func examTaken() throws {
        let f = try fixture(autoThreshold: 7, components: [
            ComponentSpec(name: "Работы", weight: "0.5", works: [WorkSpec(score: 9)]),
            ComponentSpec(name: "Экзамен", weight: "0.5", isExam: true, works: [WorkSpec(score: 6)]),
        ])
        #expect(report(f).autoState == .examTaken)
    }

    @Test("Порог выше 10 — автомат недостижим, считается обычный прогноз")
    func impossible() throws {
        let f = try fixture(autoThreshold: 11, components: [
            ComponentSpec(name: "Работы", weight: "0.5"),
            ComponentSpec(name: "Экзамен", weight: "0.5", isExam: true),
        ])
        #expect(report(f).autoState == .impossible)
    }
}

// MARK: - Округление и статусы

@Suite("Округление")
struct RoundingTests {
    @Test("Арифметическое: 5.5 → 6, 6.4 → 6")
    func arithmetic() {
        #expect(Rounding.passFrom35.grade(5.5) == 6)
        #expect(Rounding.passFrom35.grade(6.4) == 6)
        #expect(Rounding.passFrom35.grade(3.5) == 4)
        #expect(Rounding.passFrom4.grade(3.5) == 3) // «4 от 4.0»
        #expect(Rounding.passFrom4.grade(3.7) == 3)
        #expect(Rounding.passFrom4.grade(4.0) == 4)
        // выше четвёрки обе схемы округляют одинаково
        #expect(Rounding.passFrom4.grade(7.5) == 8)
    }

    @Test("Минимальный сырой балл для цели")
    func rawNeeded() {
        #expect(Rounding.passFrom35.rawNeeded(for: 4) == 3.5)
        #expect(Rounding.passFrom4.rawNeeded(for: 4) == 4.0)
        #expect(Rounding.passFrom4.rawNeeded(for: 8) == 7.5)
    }
}

@Suite("Сдачи")
struct SubmissionTests {
    @Test("normalizedValue по статусам")
    func values() throws {
        let f = try fixture(components: [
            ComponentSpec(weight: "1", works: [
                WorkSpec(title: "сдано", score: 7, status: .passed),
                WorkSpec(title: "не сдано", status: .failed),
                WorkSpec(title: "не сдано до сих пор", status: .pending),
            ]),
        ])
        let items = f.module.sortedComponents[0].sortedAssignments
        #expect(items[0].normalizedValue == 7)
        #expect(items[1].normalizedValue == 0)
        #expect(items[2].normalizedValue == nil)
    }

    @Test("Дедлайн «накануне» — 23:59 предыдущего дня")
    func dayBefore() throws {
        let cal = Calendar.ru
        let lecture = cal.date(from: DateComponents(year: 2026, month: 12, day: 15, hour: 10, minute: 0))!
        let d = ClassLink.dayBefore.deadline(forClassAt: lecture)
        let comps = cal.dateComponents([.month, .day, .hour, .minute], from: d)
        #expect(comps.month == 12 && comps.day == 14 && comps.hour == 23 && comps.minute == 59)
        #expect(ClassLink.atStart.deadline(forClassAt: lecture) == lecture)
    }
}

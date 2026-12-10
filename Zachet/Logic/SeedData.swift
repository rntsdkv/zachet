import Foundation
import SwiftData

enum SeedData {
    private typealias Part = (name: String, weight: String, group: Bool)

    static func insert(into context: ModelContext) {
        let year = "2026/2027"

        let ai = Subject(name: "Искусственный интеллект в мультимедиа", colorHex: "#B197FC")
        ai.studyModules = [1, 2, 3]
        context.insert(ai)
        addModule(to: ai, number: 2, year: year, parts: [
            ("ПР 1. Работа с изображениями на Python", "0.2", false),
            ("ПР 2. Знакомство с PyTorch", "0.2", false),
            ("ПР 3. Архитектура ResNet", "0.2", false),
            ("ПР 4. Классификация изображений", "0.1", false),
            ("ПР 5. Обнаружение объектов", "0.15", false),
            ("ПР 6. Трекинг объектов", "0.15", false),
        ], context: context)
        addModule(to: ai, number: 3, year: year, parts: [
            ("ПР 7. Распознавание лиц", "0.35", false),
            ("ПР 8. Генеративные модели", "0.5", false),
            ("ПР 9. DeepFake", "0.15", false),
        ], context: context)

        let web = Subject(name: "Проектирование веб-приложений", colorHex: "#38D9A9")
        web.studyModules = [1, 2, 3]
        context.insert(web)
        addModule(to: web, number: 1, year: year, parts: [
            ("Представление проекта", "7/15", false),
            ("RAT-PoC", "8/15", false),
        ], context: context)
        addModule(to: web, number: 3, year: year, parts: [
            ("Активность", "10/85", true),
            ("Практические", "15/85", true),
            ("Квизы", "14/85", true),
            ("Опросы", "5/85", true),
            ("Прототип", "11/85", false),
            ("MVP", "14/85", false),
            ("Внедрение", "16/85", false),
        ], context: context)
    }

    #if DEBUG
    /// Sample grades, deadlines and tasks for checking the UI (launch with `-demoGrades YES`).
    static func insertDemo(into context: ModelContext) {
        let assignments = (try? context.fetch(FetchDescriptor<Assignment>())) ?? []
        let cal = Calendar.ru
        func find(_ prefix: String) -> Assignment? { assignments.first { $0.title.hasPrefix(prefix) } }
        if let a = find("Представление") {
            a.status = .passed
            a.score = 6
            a.deadline = cal.date(byAdding: .day, value: -3, to: .now)
        }
        if let a = find("RAT-PoC") {
            a.blocking = .block
            a.threshold = 4
            a.deadline = cal.date(byAdding: .hour, value: 50, to: .now)
            let t = TaskItem(title: "Дописать RAT-PoC", due: a.deadline, subject: a.subject)
            context.insert(t)
            t.assignment = a
            t.status = .inProgress
            for (i, title) in ["Схема архитектуры", "Прототип API", "Слайды"].enumerated() {
                let sub = Subtask(title: title, order: i)
                context.insert(sub)
                sub.task = t
                sub.done = i == 0
            }
        }
        let personal = TaskItem(title: "Продлить пропуск", due: cal.date(byAdding: .day, value: 1, to: .now))
        context.insert(personal)
    }
    #endif

    private static func addModule(to subject: Subject, number: Int, year: String, parts: [Part], context: ModelContext) {
        let module = Module(number: number, year: year)
        context.insert(module)
        module.subject = subject
        for (i, p) in parts.enumerated() {
            let comp = GradeComponent(name: p.name, weightText: p.weight, isGroup: p.group, order: i)
            context.insert(comp)
            comp.module = module
            if !p.group {
                let a = Assignment(title: p.name, order: 0)
                context.insert(a)
                a.component = comp
            }
        }
    }
}

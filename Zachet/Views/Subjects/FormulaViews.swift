import SwiftUI
import SwiftData

/// Weight, type and exam flag of a formula element. Used inside the work sheet and the group sheet.
struct ComponentFormulaFields: View {
    @Bindable var component: GradeComponent
    var editableName: Bool
    @Environment(\.modelContext) private var context

    var body: some View {
        if editableName {
            TextField("Название элемента", text: $component.name)
        }
        HStack {
            Text("Вес")
            Spacer()
            TextField("0.2 · 7/15 · 20%", text: $component.weightText)
                .keyboardType(.numbersAndPunctuation)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .frame(maxWidth: 140)
            if let share = Self.share(of: component) {
                Text("\(Int((share * 100).rounded()))%")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(Theme.textSecondary)
                    .frame(minWidth: 40, alignment: .trailing)
            }
        }
        Picker("Тип", selection: Binding(get: { component.isGroup }, set: setGroup)) {
            Text("Одна работа").tag(false)
            Text("Группа (среднее)").tag(true)
        }
        .pickerStyle(.segmented)
        .disabled(component.isGroup && component.assignments.count > 1)
        Toggle("Экзамен", isOn: $component.isExam)
    }

    private func setGroup(_ group: Bool) {
        component.isGroup = group
        if !group {
            if let only = component.assignments.first {
                only.title = component.name
            } else {
                let a = Assignment(title: component.name, order: 0)
                context.insert(a)
                a.component = component
            }
        }
    }

    /// Share of the element in its attestation total (weights are normalized).
    static func share(of component: GradeComponent) -> Double? {
        guard let module = component.module, component.weight > 0 else { return nil }
        let total = module.components.reduce(0) { $0 + max($1.weight, 0) }
        return total > 0 ? component.weight / total : nil
    }

    static func footer(for component: GradeComponent) -> String {
        guard let module = component.module else { return "" }
        let sum = module.components.reduce(0) { $0 + max($1.weight, 0) }
        var parts: [String] = []
        if !component.weightText.isEmpty && WeightParser.parse(component.weightText) == nil {
            parts.append("Вес не распознан — пиши 0.2, 7/15 или 20%.")
        }
        parts.append("Сумма весов в аттестации: \(Fmt.num(sum))\(abs(sum - 1) > 0.005 ? " — при расчёте нормируется до 1" : " ✓")")
        if component.isGroup { parts.append("Вес общий для всех работ группы, оценка — среднее по ним.") }
        if component.isExam { parts.append("Экзамен не нужен, если в настройках аттестации включён автомат и накоп выше порога.") }
        return parts.joined(separator: " ")
    }
}

/// Settings of a group element (e.g. «Квизы») — name, weight, exam flag.
struct ComponentSheet: View {
    @Bindable var component: GradeComponent
    let isNew: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var confirmDelete = false

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section {
                        ComponentFormulaFields(component: component, editableName: true)
                    } footer: {
                        Text(ComponentFormulaFields.footer(for: component))
                    }

                    if !component.assignments.isEmpty {
                        Section("Работы") {
                            ForEach(component.sortedAssignments) { a in
                                AssignmentRow(assignment: a)
                            }
                        }
                    }

                    if !isNew {
                        Section {
                            Button("Удалить элемент", role: .destructive) { confirmDelete = true }
                        }
                    }
                }
                .listRowBackground(Theme.card)
            }
            .screenBackground()
            .navigationTitle(isNew ? "Новый элемент" : component.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if isNew {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Отмена") {
                            context.delete(component)
                            dismiss()
                        }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") {
                        if component.name.trimmingCharacters(in: .whitespaces).isEmpty { component.name = "Элемент" }
                        dismiss()
                    }
                }
            }
            .confirmationDialog("Удалить «\(component.name)» вместе с \(component.assignments.count) раб.?",
                                isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Удалить", role: .destructive) {
                    context.delete(component)
                    dismiss()
                }
            }
        }
    }
}

/// Attestation-level settings: module number, year, automatic grade, weight in the course total.
struct AttestationSettingsSheet: View {
    @Bindable var module: Module
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var autoText: String
    @State private var confirmDelete = false

    init(module: Module) {
        self._module = Bindable(module)
        _autoText = State(initialValue: module.autoThreshold.map(Fmt.num) ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section("Аттестация в модуле") {
                        Picker("Модуль", selection: $module.number) {
                            ForEach(1...4, id: \.self) { Text("\($0)").tag($0) }
                        }
                        .pickerStyle(.segmented)
                        TextField("Учебный год", text: $module.year)
                    }

                    Section {
                        HStack {
                            Text("Автомат от")
                            Spacer()
                            TextField("нет", text: $autoText)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 70)
                                .onChange(of: autoText) { _, v in module.autoThreshold = Fmt.parse(v) }
                        }
                        HStack {
                            Text("Вес в итоге курса")
                            Spacer()
                            TextField("—", text: $module.courseWeightText)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 70)
                        }
                    } footer: {
                        Text("Автомат: если накоп без экзамена ≥ порога, экзамен не нужен. Экзамен отмечается в настройках элемента.")
                    }

                    Section {
                        Button("Удалить аттестацию", role: .destructive) { confirmDelete = true }
                    }
                }
                .listRowBackground(Theme.card)
            }
            .screenBackground()
            .navigationTitle("Настройки аттестации")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } }
            }
            .confirmationDialog("Удалить аттестацию со всеми оценками?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Удалить", role: .destructive) {
                    context.delete(module)
                    dismiss()
                }
            }
        }
    }
}

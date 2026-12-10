import SwiftUI
import SwiftData

struct SubjectDetailView: View {
    @Bindable var subject: Subject
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDelete = false

    var body: some View {
        List {
            Group {
                Section("Аттестации") {
                    ForEach(subject.sortedModules) { m in
                        NavigationLink(value: m) {
                            ModuleRow(module: m, subject: subject)
                        }
                    }
                    .onDelete { idx in
                        let list = subject.sortedModules
                        idx.forEach { context.delete(list[$0]) }
                    }
                    Menu {
                        ForEach(1...4, id: \.self) { n in
                            Button("В \(n) модуле") { addModule(n) }
                        }
                    } label: {
                        Label("Добавить аттестацию", systemImage: "plus")
                    }
                    if let total = GradeInsights.courseTotal(subject) {
                        LabeledContent("Итог курса по весам модулей") {
                            Text("\(Fmt.num(total)) → \(subject.rounding.grade(total))")
                                .font(.body.weight(.semibold).monospacedDigit())
                        }
                    }
                }

                Section {
                    TextField("Название (как в расписании)", text: $subject.name)
                    PalettePicker(hex: $subject.colorHex)
                    DurationPicker(modules: $subject.studyModules)
                    Stepper("Цель: \(Fmt.num(subject.target))", value: $subject.target, in: 1...10, step: 1)
                    Picker("Удовлетворительно", selection: Binding(get: { subject.rounding }, set: { subject.rounding = $0 })) {
                        ForEach(Rounding.allCases) { Text($0.title).tag($0) }
                    }
                } header: {
                    Text("Настройки")
                }

                if !subject.tasks.isEmpty {
                    Section("Задачи") {
                        ForEach(subject.tasks.sorted { ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture) }) { t in
                            Label(t.title.isEmpty ? "Без названия" : t.title,
                                  systemImage: t.isDone ? "checkmark.circle.fill" : "circle")
                        }
                    }
                }

                Section {
                    Button("Удалить предмет", role: .destructive) { confirmDelete = true }
                }
            }
            .listRowBackground(Theme.card)
        }
        .screenBackground()
        .navigationTitle(subject.name)
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Удалить «\(subject.name)» со всеми оценками?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Удалить", role: .destructive) {
                context.delete(subject)
                dismiss()
            }
        }
    }

    private func addModule(_ n: Int) {
        let m = Module(number: n, year: AcademicCalendar.yearLabel())
        context.insert(m)
        m.subject = subject
    }
}

private struct DurationPicker: View {
    @Binding var modules: Set<Int>

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Продолжительность")
            HStack(spacing: 8) {
                ForEach(1...4, id: \.self) { n in
                    let on = modules.contains(n)
                    Button {
                        if on { modules.remove(n) } else { modules.insert(n) }
                    } label: {
                        VStack(spacing: 0) {
                            Text("\(n)").font(.headline)
                            Text("модуль").font(.caption2)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(on ? Theme.accent.opacity(Theme.selectedFill) : Theme.cardRaised, in: RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(on ? Theme.accent : .clear, lineWidth: 1.5))
                        .overlay(alignment: .topTrailing) {
                            if n == AcademicCalendar.currentModule {
                                Circle().fill(Theme.good).frame(width: 6, height: 6).padding(6)
                            }
                        }
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(on ? Theme.text : Theme.textSecondary)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

private struct ModuleRow: View {
    let module: Module
    let subject: Subject

    var body: some View {
        let r = GradeInsights.report(module)
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(module.title).font(.body.weight(.medium))
                    if GradeInsights.activeAttestation(of: subject) == module {
                        Text("текущая").font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6).padding(.vertical, 1)
                            .background(Theme.accent.opacity(Theme.softFill), in: Capsule())
                    }
                }
                NeedText(need: r.need(target: subject.target), target: subject.target)
                    .font(.caption)
                    .lineLimit(1)
            }
            Spacer()
            Text(Fmt.num(r.guaranteed))
                .font(.headline.monospacedDigit())
                .foregroundStyle(Theme.gradeColor(r.guaranteed, target: subject.target))
        }
    }
}

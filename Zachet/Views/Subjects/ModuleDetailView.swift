import SwiftUI
import SwiftData

struct ModuleDetailView: View {
    @Bindable var module: Module
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var showSettings = false
    @State private var selected: Assignment?
    @State private var newAssignment: Assignment?
    @State private var editingComponent: GradeComponent?
    @State private var newComponent: GradeComponent?

    var body: some View {
        let subject = module.subject
        List {
            Group {
                if let subject {
                    Section {
                        ModuleReportCard(report: GradeInsights.report(module), subject: subject)
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Color.clear)
                    }
                }

                ForEach(module.sortedComponents) { comp in
                    Section {
                        ForEach(comp.sortedAssignments) { a in
                            AssignmentRow(assignment: a, showTitle: comp.isGroup)
                                .contentShape(Rectangle())
                                .onTapGesture { selected = a }
                        }
                        .onDelete { idx in
                            let list = comp.sortedAssignments
                            idx.forEach { context.delete(list[$0]) }
                        }
                        if comp.isGroup {
                            Button {
                                let a = Assignment(title: "\(comp.name) \(comp.assignments.count + 1)",
                                                   order: (comp.assignments.map(\.order).max() ?? -1) + 1)
                                context.insert(a)
                                a.component = comp
                                newAssignment = a
                            } label: {
                                Label("Добавить работу", systemImage: "plus")
                                    .font(.subheadline)
                            }
                        }
                    } header: {
                        HStack(spacing: 6) {
                            Text(comp.name.isEmpty ? "Без названия" : comp.name)
                            if comp.isExam { Image(systemName: "graduationcap") }
                            Spacer()
                            Text(weightLabel(comp)).monospacedDigit()
                            if comp.isGroup {
                                Button {
                                    editingComponent = comp
                                } label: {
                                    Image(systemName: "slider.horizontal.3")
                                }
                                .buttonStyle(.borderless)
                                .accessibilityLabel("Настройки элемента")
                            }
                        }
                    } footer: {
                        if comp.isGroup {
                            Text("Среднее по \(comp.assignments.count) раб.")
                        }
                    }
                }

                if module.components.isEmpty {
                    Section {
                        Text("Элементы формулы: проекты, контрольные, квизы, экзамен. Вес задаётся в настройках элемента.")
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
            }
            .listRowBackground(Theme.card)
        }
        .screenBackground()
        .safeAreaInset(edge: .bottom) {
            Menu {
                Button {
                    addSingle()
                } label: {
                    Label("Одна работа", systemImage: "doc")
                }
                Button {
                    addGroup()
                } label: {
                    Label("Группа работ (среднее)", systemImage: "square.stack")
                }
            } label: {
                Label("Добавить элемент", systemImage: "plus")
                    .font(.body.weight(.semibold))
                    .padding(.horizontal, 22)
                    .frame(height: 50)
                    .background(Theme.accent, in: Capsule())
                    .foregroundStyle(Theme.onAccent)
                    .shadow(color: Theme.floatingShadow, radius: 12, y: 4)
            }
            .padding(.bottom, 8)
        }
        .navigationTitle("\(subject?.name ?? "") · \(module.number) мод.")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showSettings = true
                } label: {
                    Label("Настройки аттестации", systemImage: "gearshape")
                }
            }
        }
        .sheet(isPresented: $showSettings, onDismiss: {
            if module.isDeleted { dismiss() }
        }) { AttestationSettingsSheet(module: module) }
        .sheet(item: $selected) { AssignmentSheet(assignment: $0) }
        .sheet(item: $newAssignment) { AssignmentSheet(assignment: $0, isNew: true) }
        .sheet(item: $editingComponent) { ComponentSheet(component: $0, isNew: false) }
        .sheet(item: $newComponent) { ComponentSheet(component: $0, isNew: true) }
        #if DEBUG
        .onAppear {
            // Debug hook: `-openAssignment "Представление"` opens that work's sheet.
            guard let prefix = UserDefaults.standard.string(forKey: "openAssignment") else { return }
            selected = module.components.flatMap(\.assignments).first { $0.title.hasPrefix(prefix) }
        }
        #endif
    }

    private var nextOrder: Int { (module.components.map(\.order).max() ?? -1) + 1 }

    private func addSingle() {
        let c = GradeComponent(name: "", weightText: "", order: nextOrder)
        context.insert(c)
        c.module = module
        let a = Assignment(title: "", order: 0)
        context.insert(a)
        a.component = c
        newAssignment = a
    }

    private func addGroup() {
        let c = GradeComponent(name: "", weightText: "", isGroup: true, order: nextOrder)
        context.insert(c)
        c.module = module
        newComponent = c
    }

    private func weightLabel(_ comp: GradeComponent) -> String {
        guard let share = ComponentFormulaFields.share(of: comp) else { return "вес?" }
        return "\(Int((share * 100).rounded()))%"
    }
}

struct AssignmentRow: View {
    let assignment: Assignment
    var showTitle = true

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: assignment.status.icon)
                .font(.title3)
                .foregroundStyle(statusColor)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(showTitle ? assignment.title : "Оценка")
                        .font(.subheadline.weight(.medium))
                    if assignment.blocking != .none {
                        Text(assignment.blocking.title)
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 5).padding(.vertical, 1)
                            .background((assignment.blocking == .block ? Theme.bad : Theme.warn).opacity(Theme.softFill), in: Capsule())
                            .foregroundStyle(assignment.blocking == .block ? Theme.bad : Theme.warn)
                    }
                }
                HStack(spacing: 6) {
                    if let d = assignment.deadline {
                        Text(Fmt.relative(d))
                            .foregroundStyle(assignment.isOverdue ? Theme.bad : Theme.textSecondary)
                    } else {
                        Text("без дедлайна")
                    }
                    if assignment.status != .pending {
                        Text("· \(assignment.status.title.lowercased())")
                    }
                }
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            if let v = assignment.normalizedValue {
                VStack(alignment: .trailing, spacing: 0) {
                    Text(Fmt.num(v)).font(.headline.monospacedDigit())
                    if assignment.maxScore != 10 || assignment.status == .late {
                        Text("\(Fmt.num(assignment.score ?? 0))/\(Fmt.num(assignment.maxScore))\(assignment.status == .late ? " ×\(Fmt.num(assignment.coefficient))" : "")")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
            }
        }
        .padding(.vertical, 2)
    }

    private var statusColor: Color {
        switch assignment.status {
        case .passed: Theme.good
        case .failed: Theme.bad
        case .late: Theme.warn
        case .awaiting: Theme.accent
        case .pending: assignment.isOverdue ? Theme.bad : Theme.textSecondary
        }
    }
}

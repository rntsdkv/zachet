import SwiftUI
import SwiftData

struct SubjectsScreen: View {
    @Environment(\.modelContext) private var context
    @Environment(ScheduleStore.self) private var schedule
    @Query(sort: \Subject.name) private var subjects: [Subject]
    @State private var showImport = false
    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Group {
                Section("Идут сейчас · \(AcademicCalendar.currentModule) модуль") {
                    let active = subjects.filter { GradeInsights.isStudiedNow($0) || GradeInsights.activeAttestation(of: $0) != nil }
                    if active.isEmpty {
                        Text("Нет предметов в текущем модуле").foregroundStyle(Theme.textSecondary)
                    }
                    ForEach(active) { s in
                        NavigationLink(value: s) { SubjectRow(subject: s) }
                    }
                }

                let other = subjects.filter { !GradeInsights.isStudiedNow($0) && GradeInsights.activeAttestation(of: $0) == nil }
                if !other.isEmpty {
                    Section("Не в этом модуле") {
                        ForEach(other) { s in
                            NavigationLink(value: s) { SubjectRow(subject: s) }
                        }
                    }
                }
                }
                .listRowBackground(Theme.card)
            }
            .screenBackground()
            .navigationTitle("Предметы")
            .navigationDestination(for: Subject.self) { SubjectDetailView(subject: $0) }
            .navigationDestination(for: Module.self) { ModuleDetailView(module: $0) }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button {
                            showImport = true
                        } label: {
                            Label("Из расписания", systemImage: "calendar.badge.plus")
                        }
                        Button {
                            let s = Subject(name: "Новый предмет", colorHex: Theme.palette.randomElement()!)
                            s.studyModules = [AcademicCalendar.currentModule]
                            context.insert(s)
                            let m = Module(number: AcademicCalendar.currentModule, year: AcademicCalendar.yearLabel())
                            context.insert(m)
                            m.subject = s
                            path.append(s)
                        } label: {
                            Label("Новый предмет", systemImage: "plus")
                        }
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $showImport) {
                ImportSubjectsSheet(existing: subjects)
            }
            .onAppear(perform: openFromLaunchArguments)
        }
    }
}

extension SubjectsScreen {
    /// Debug hook: `-openSubject "Проектирование" -openModule 1` pushes a screen on launch.
    private func openFromLaunchArguments() {
        #if DEBUG
        let defaults = UserDefaults.standard
        guard path.isEmpty, let prefix = defaults.string(forKey: "openSubject"),
              let s = subjects.first(where: { $0.name.hasPrefix(prefix) }) else { return }
        path.append(s)
        let n = defaults.integer(forKey: "openModule")
        if let m = s.modules.first(where: { $0.number == n }) { path.append(m) }
        #endif
    }
}

struct SubjectRow: View {
    let subject: Subject

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 3)
                .fill(Color(hex: subject.colorHex))
                .frame(width: 6, height: 40)
            VStack(alignment: .leading, spacing: 3) {
                Text(subject.name).font(.body.weight(.medium)).lineLimit(2)
                if let m = GradeInsights.activeAttestation(of: subject) {
                    NeedText(need: GradeInsights.report(m).need(target: subject.target), target: subject.target)
                        .font(.caption)
                        .lineLimit(1)
                    if m.number != AcademicCalendar.currentModule {
                        Text("аттестация в \(m.number) модуле").font(.caption2).foregroundStyle(Theme.textSecondary)
                    }
                } else {
                    Text(durationText)
                        .font(.caption).foregroundStyle(Theme.textSecondary)
                }
            }
            Spacer()
            if let m = GradeInsights.activeAttestation(of: subject) {
                let r = GradeInsights.report(m)
                Text(String(subject.rounding.grade(r.guaranteed)))
                    .font(.title3.weight(.bold).monospacedDigit())
                    .foregroundStyle(Theme.gradeColor(r.guaranteed, target: subject.target))
            }
        }
        .padding(.vertical, 2)
    }

    private var durationText: String {
        var parts: [String] = []
        if !subject.studyModules.isEmpty {
            parts.append("идёт: " + subject.studyModules.sorted().map(String.init).joined(separator: ", ") + " мод.")
        }
        if !subject.modules.isEmpty {
            parts.append("аттестации: " + subject.sortedModules.map { "\($0.number)" }.joined(separator: ", "))
        }
        return parts.isEmpty ? "модули не заданы" : parts.joined(separator: " · ")
    }
}

struct ImportSubjectsSheet: View {
    let existing: [Subject]
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(ScheduleStore.self) private var schedule
    @State private var selected: Set<String> = []

    var body: some View {
        NavigationStack {
            List {
                Group {
                    let existingKeys = Set(existing.map { SubjectName.key($0.name) })
                    let names = schedule.subjectNames.filter { !existingKeys.contains(SubjectName.key($0)) }
                    if names.isEmpty {
                        ContentUnavailableView("Все предметы уже добавлены", systemImage: "checkmark.circle",
                                               description: Text(schedule.events.isEmpty ? "Расписание ещё не загружено" : ""))
                    }
                    ForEach(names, id: \.self) { name in
                        Button {
                            if selected.contains(name) { selected.remove(name) } else { selected.insert(name) }
                        } label: {
                            HStack {
                                Circle().fill(Color(hex: Theme.colorHex(for: name))).frame(width: 10, height: 10)
                                Text(name).foregroundStyle(Theme.text)
                                Spacer()
                                Image(systemName: selected.contains(name) ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(selected.contains(name) ? Theme.accent : Theme.textSecondary)
                            }
                        }
                    }
                }
                .listRowBackground(Theme.card)
            }
            .screenBackground()
            .navigationTitle("Из расписания")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Добавить \(selected.count)") {
                        for name in selected.sorted() {
                            let s = Subject(name: name, colorHex: Theme.colorHex(for: name))
                            s.studyModules = [AcademicCalendar.currentModule]
                            context.insert(s)
                            let m = Module(number: AcademicCalendar.currentModule, year: AcademicCalendar.yearLabel())
                            context.insert(m)
                            m.subject = s
                        }
                        dismiss()
                    }
                    .disabled(selected.isEmpty)
                }
            }
        }
    }
}

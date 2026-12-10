import SwiftUI
import SwiftData

struct TodayView: View {
    @Environment(ScheduleStore.self) private var schedule
    @Query(sort: \Subject.name) private var subjects: [Subject]
    @State private var selectedItem: AgendaItem?
    @State private var showSettings = false
    @State private var connectingSchedule = false
    private var agenda = AgendaQuery()

    var body: some View {
        let data = agenda.unfiltered
        let cal = Calendar.ru
        let now = Date.now
        let todayItems = data.items(on: now).filter { !$0.isDeadline }
        let tomorrow = cal.date(byAdding: .day, value: 1, to: now)!
        let tomorrowItems = data.items(on: tomorrow).filter { !$0.isDeadline }
        let today = cal.startOfDay(for: now)
        let day = { (n: Int) in cal.date(byAdding: .day, value: n, to: today)! }
        let deadlines = data.items(from: day(-14), to: day(366)).filter { $0.isDeadline && !$0.done }
        // Overdue ones stay in «сегодня» until they're done.
        let dueToday = deadlines.filter { $0.start < day(1) }
        let dueTomorrow = deadlines.filter { $0.start >= day(1) && $0.start < day(2) }
        let dueWeek = deadlines.filter { $0.start >= day(2) && $0.start < day(8) }
        let dueLater = deadlines.filter { $0.start >= day(8) }
        let risks = GradeInsights.risks(subjects)

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Text(Fmt.date(now, "EEEE, d MMMM").capitalizedFirst)
                        .font(.largeTitle.weight(.bold))

                    if !schedule.hasLink {
                        Button { connectingSchedule = true } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "calendar.badge.plus")
                                    .font(.title2)
                                    .foregroundStyle(Theme.accent)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Подключи расписание").font(.subheadline.weight(.semibold))
                                    Text("Пары из HSE App появятся здесь и в календаре")
                                        .font(.caption).foregroundStyle(Theme.textSecondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.textTertiary)
                            }
                            .card()
                        }
                        .buttonStyle(.plain)
                    }

                    if let error = schedule.errorText {
                        Label(error, systemImage: "wifi.exclamationmark")
                            .font(.caption).foregroundStyle(Theme.warn)
                    }

                    if !risks.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            SectionTitle(title: "Риски")
                            ForEach(risks) { risk in
                                NavigationLink(value: risk.module ?? risk.subject.modules.first) {
                                    RiskCard(risk: risk)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    deadlinesSection(title: "Дедлайны сегодня", items: dueToday, showDate: false)

                    classesSection(title: "Пары сегодня", items: todayItems, fallbackTitle: "Завтра", fallback: tomorrowItems)

                    deadlinesSection(title: "Дедлайны завтра", items: dueTomorrow, showDate: false)
                    deadlinesSection(title: "На неделе", items: dueWeek, showDate: true)
                    deadlinesSection(title: "Позже", items: dueLater, showDate: true)

                    if deadlines.isEmpty {
                        Text("Дедлайнов нет").foregroundStyle(Theme.textSecondary).card()
                    }
                }
                .padding()
            }
            .screenBackground()
            .refreshable { await schedule.refresh() }
            .navigationDestination(for: Module?.self) { m in
                if let m { ModuleDetailView(module: m) }
            }
            .navigationDestination(for: Module.self) { ModuleDetailView(module: $0) }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                    }
                }
            }
            .sheet(item: $selectedItem) { AgendaDetailSheet(item: $0) }
            .sheet(isPresented: $showSettings) { SettingsView() }
            .sheet(isPresented: $connectingSchedule) { ScheduleLinkSheet() }
        }
    }

    @ViewBuilder
    private func deadlinesSection(title: String, items: [AgendaItem], showDate: Bool) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(title: title, trailing: "\(items.count)")
                VStack(spacing: 12) {
                    ForEach(items) { item in
                        let overdue = item.start < .now
                        HStack {
                            AgendaRow(item: item, showDate: showDate || overdue && !Calendar.ru.isDateInToday(item.start))
                            if overdue {
                                Text("просрочено").font(.caption2.weight(.bold)).foregroundStyle(Theme.bad)
                            }
                        }
                        .onTapGesture { selectedItem = item }
                    }
                }
                .card()
            }
        }
    }

    @ViewBuilder
    private func classesSection(title: String, items: [AgendaItem], fallbackTitle: String, fallback: [AgendaItem]) -> some View {
        let upcoming = items.filter { ($0.end ?? $0.start) > .now }
        let showFallback = upcoming.isEmpty
        let shown = showFallback ? fallback : items
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: showFallback ? fallbackTitle : title,
                         trailing: shown.isEmpty ? nil : Plural.ru(shown.filter { !$0.cancelled && !$0.skipped }.count, "пара", "пары", "пар"))
            if shown.isEmpty {
                Text(showFallback ? "Пар нет — можно выдохнуть" : "Пар нет").foregroundStyle(Theme.textSecondary).card()
            } else {
                VStack(spacing: 12) {
                    ForEach(shown) { item in
                        AgendaRow(item: item, showTodos: true)
                            .opacity((item.end ?? item.start) < .now ? 0.45 : 1)
                            .onTapGesture { selectedItem = item }
                    }
                }
                .card()
            }
        }
    }
}

private struct RiskCard: View {
    let risk: Risk

    var body: some View {
        let color = risk.level == .danger ? Theme.bad : Theme.warn
        HStack(spacing: 12) {
            Image(systemName: risk.level == .danger ? "exclamationmark.octagon.fill" : "exclamationmark.triangle.fill")
                .font(.title3)
                .foregroundStyle(color)
            VStack(alignment: .leading, spacing: 2) {
                Text(risk.subject.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                Text(risk.text).font(.caption).foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.textTertiary)
        }
        .padding(12)
        .background(color.opacity(Theme.riskFill), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(color.opacity(Theme.riskStroke), lineWidth: 1))
    }
}

struct SettingsView: View {
    @Environment(ScheduleStore.self) private var schedule
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @AppStorage("moduleOverride") private var moduleOverride = 0
    @AppStorage("notificationsOn") private var notificationsOn = true
    @AppStorage("lastBackupAt") private var lastBackupAt = 0.0
    @State private var exportDocument: BackupDocument?
    @State private var showExporter = false
    @State private var showImporter = false
    @State private var pendingImport: Backup?
    @State private var message: String?
    @State private var editingLink = false

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section {
                        if schedule.hasLink {
                            Text(schedule.urlString)
                                .font(.caption.monospaced())
                                .foregroundStyle(Theme.textSecondary)
                                .lineLimit(2)
                                .truncationMode(.middle)
                        }
                        Button(schedule.hasLink ? "Изменить ссылку" : "Подключить расписание") { editingLink = true }
                        if schedule.hasLink {
                            Button {
                                Task { await schedule.refresh() }
                            } label: {
                                HStack {
                                    Text("Обновить сейчас")
                                    Spacer()
                                    if schedule.isLoading { ProgressView() }
                                }
                            }
                        }
                        if let updated = schedule.lastUpdated {
                            LabeledContent("Обновлено", value: Fmt.date(updated, "d MMM, HH:mm"))
                        }
                        LabeledContent("Занятий в этом году", value: "\(schedule.events.count)")
                        if let error = schedule.errorText {
                            Text(error).foregroundStyle(Theme.bad)
                        }
                    } header: {
                        Text("Расписание")
                    } footer: {
                        Text("Подписка на календарь из HSE App. Ссылка проверяется перед сохранением.")
                    }

                    Section("Текущий модуль") {
                        Picker("Модуль", selection: $moduleOverride) {
                            Text("Авто (\(AcademicCalendar.autoModule()))").tag(0)
                            ForEach(1...4, id: \.self) { Text("\($0)").tag($0) }
                        }
                    }

                    Section {
                        Toggle("Уведомления", isOn: $notificationsOn)
                            .onChange(of: notificationsOn) { _, on in
                                if on { Notifier.requestAuthorization() }
                                Notifier.reschedule(context: context, events: schedule.events)
                            }
                    } footer: {
                        Text("Дедлайны — за день и за 3 часа. Пары с пометками («Контрольная», «Обязательно прийти» и т.д.) — за час.")
                    }

                    Section {
                        Button {
                            exportBackup()
                        } label: {
                            Label("Экспортировать", systemImage: "square.and.arrow.up")
                        }
                        Button {
                            showImporter = true
                        } label: {
                            Label("Импортировать", systemImage: "square.and.arrow.down")
                        }
                        if lastBackupAt > 0 {
                            LabeledContent("Последний экспорт", value: Fmt.date(Date(timeIntervalSince1970: lastBackupAt), "d MMM, HH:mm"))
                        }
                    } header: {
                        Text("Резервная копия")
                    } footer: {
                        Text("Предметы, формулы, оценки, задачи, правки пар и настройки — в один JSON-файл. Сохрани его в «Файлы» или iCloud Drive. Импорт заменяет все текущие данные.")
                    }
                }
                .listRowBackground(Theme.card)
            }
            .screenBackground()
            .sheet(isPresented: $editingLink) { ScheduleLinkSheet() }
            .fileExporter(isPresented: $showExporter, document: exportDocument, contentType: .json,
                          defaultFilename: Backup.fileName) { result in
                switch result {
                case .success: lastBackupAt = Date.now.timeIntervalSince1970
                case .failure(let error): message = error.localizedDescription
                }
            }
            .confirmationDialog("Заменить все данные копией?", isPresented: Binding(
                get: { pendingImport != nil }, set: { if !$0 { pendingImport = nil } }),
                                titleVisibility: .visible, presenting: pendingImport) { backup in
                Button("Заменить", role: .destructive) { restore(backup) }
            } message: { backup in
                Text("Копия от \(Fmt.date(backup.exportedAt, "d MMMM, HH:mm")): \(backup.summary). Текущие предметы, оценки и задачи будут удалены.")
            }
            .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK", role: .cancel) {}
            }
            .navigationTitle("Настройки")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } }
            }
        }
        // Separate view from `.fileExporter`: two file panels on one view conflict.
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json]) { result in
            switch result {
            case .success(let url): readBackup(at: url)
            case .failure(let error): message = error.localizedDescription
            }
        }
    }

    private func exportBackup() {
        do {
            try context.save()
            exportDocument = BackupDocument(data: try Backup.make(from: context).encoded())
            showExporter = true
        } catch {
            message = "Не удалось собрать копию: \(error.localizedDescription)"
        }
    }

    private func readBackup(at url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            pendingImport = try Backup.decode(Data(contentsOf: url))
        } catch let error as Backup.Failure {
            message = error.localizedDescription
        } catch {
            message = "Это не резервная копия «Зачёта» или файл повреждён."
        }
    }

    private func restore(_ backup: Backup) {
        do {
            try backup.restore(into: context)
            if let url = backup.settings.scheduleURL, url != schedule.urlString {
                schedule.urlString = url
            }
            Task {
                await schedule.refresh()
                Notifier.reschedule(context: context, events: schedule.events)
            }
            message = "Готово: \(backup.summary)."
        } catch {
            message = "Не удалось восстановить: \(error.localizedDescription)"
        }
    }
}
